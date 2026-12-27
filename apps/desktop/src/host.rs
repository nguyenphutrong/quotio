//! Connection to the Quotio host. The UI depends only on `HostClient`; today the
//! implementation speaks the `/v2` contract over loopback, the same one the macOS
//! menu bar and the iPhone app use.
use std::{net::SocketAddr, path::PathBuf, sync::Arc, time::Duration};

use anyhow::{Context as _, Result, anyhow, bail};
use futures::{FutureExt as _, future::BoxFuture};
use quotio::{
    cli::{Provider, ServeArgs},
    contract::Snapshot,
    server::{self, Embedded},
    settings::NativePreferences,
};
pub use reqwest::Method;
use serde_json::Value;
use tokio::{runtime::Runtime, sync::oneshot};

pub trait HostClient: Send + Sync + 'static {
    fn snapshot(&self) -> BoxFuture<'static, Result<Snapshot>>;
    fn refresh(&self, provider: Option<String>) -> BoxFuture<'static, Result<()>>;
    /// One request; the response body, or `Null` for an empty one. Writes carry an
    /// `Idempotency-Key`, which the host requires for account changes.
    fn call(
        &self,
        method: Method,
        path: String,
        body: Option<Value>,
    ) -> BoxFuture<'static, Result<Value>>;
    /// A write that the host runs as a background operation: send it, wait for the
    /// operation to finish, and return its `result`.
    fn mutate(
        &self,
        method: Method,
        path: String,
        body: Option<Value>,
    ) -> BoxFuture<'static, Result<Value>>;
}

/// A host error code such as `duplicate_account`, with a sentence for people.
#[derive(Debug)]
pub struct HostError {
    pub code: String,
}

impl HostError {
    pub fn code(error: &anyhow::Error) -> Option<&str> {
        error.downcast_ref::<HostError>().map(|e| e.code.as_str())
    }
}

impl std::fmt::Display for HostError {
    fn fmt(&self, f: &mut std::fmt::Formatter<'_>) -> std::fmt::Result {
        let message = match self.code.as_str() {
            "credential_storage_unavailable" | "account_storage_disabled" => {
                "the account vault is locked"
            }
            "duplicate_account" => "this account is already in Quotio",
            "provider_unavailable" => {
                "Quotio could not check this account with the provider. Check your connection and try again later."
            }
            "account_not_found" => "the account no longer exists",
            "account_busy" => "the account is busy; try again in a moment",
            "invalid_label" => "names must be 1–80 characters",
            "invalid_credential" | "credential_validation_failed" => {
                "the provider did not accept this credential"
            }
            "native_login_required" => "sign in with the provider’s own app first",
            "unsupported_operation" => "this provider does not support that",
            "oauth_failed" => "sign-in failed",
            "oauth_expired_or_cancelled" | "expired" => "sign-in expired; start again",
            "callback_port_unavailable" => {
                "another app is using the sign-in port (1455); close it and retry"
            }
            "permission_required" => "Quotio needs permission to read this login",
            "entry_required" => "choose which login to add",
            "no_saved_accounts" => "demo mode does not save accounts",
            "revision_conflict" | "settings_busy" => "settings changed elsewhere; try again",
            "setting_overridden" => "this setting is fixed by a command-line option",
            "share_port_unavailable" => "that port is already in use",
            "network_address_unavailable" => "that network address is not available",
            "invalid_share_address" => "enter an address like 192.168.1.24:6768",
            "invalid_public_url" => "enter an https:// address",
            "disable_sharing_before_changing_origin" => "turn sharing off before changing it",
            "history_storage_unavailable" => "quota history is unavailable",
            "operation_timeout" => "the host did not finish in time",
            code => return write!(f, "the host returned {code}"),
        };
        f.write_str(message)
    }
}

impl std::error::Error for HostError {}

pub struct HostOptions {
    /// Run only the deterministic `mock` provider and skip saved accounts.
    pub demo: bool,
    /// Explicitly selected Swift profile; absent means use the shared vault only.
    pub adopt_swift: Option<String>,
}

/// Host running on a private Tokio runtime inside this process.
pub struct EmbeddedHost {
    runtime: Runtime,
    base: String,
    token: Arc<str>,
    http: reqwest::Client,
    stop: Option<oneshot::Sender<()>>,
}

impl EmbeddedHost {
    pub fn start(options: HostOptions) -> Result<Self> {
        #[cfg(target_os = "linux")]
        if !options.demo {
            provide_vault_key()?;
        }
        let runtime = tokio::runtime::Builder::new_multi_thread()
            .worker_threads(2)
            .thread_name("quotio-host")
            .enable_all()
            .build()?;
        let token = random_token()?;
        let (ready_tx, ready_rx) = oneshot::channel();
        let (stop_tx, stop_rx) = oneshot::channel();
        let args = serve_args(&options)?;
        let embedded = Embedded {
            token: token.clone(),
            preferences: (!options.demo).then(first_run_preferences),
            ready: ready_tx,
            stop: stop_rx,
        };
        runtime.spawn(async move {
            if let Err(error) = server::run_embedded(args, embedded).await {
                eprintln!("Quotio host stopped: {error}");
            }
        });
        let address: SocketAddr = runtime
            .block_on(async { tokio::time::timeout(Duration::from_secs(15), ready_rx).await })
            .context("host did not start in time")?
            .map_err(|_| anyhow!("host failed to start"))?;
        let http = reqwest::Client::builder()
            .no_proxy()
            .timeout(Duration::from_secs(30))
            .build()?;
        Ok(Self {
            runtime,
            base: format!("http://{address}"),
            token: token.into(),
            http,
            stop: Some(stop_tx),
        })
    }

    pub fn client(&self) -> Arc<dyn HostClient> {
        Arc::new(LoopbackClient {
            handle: self.runtime.handle().clone(),
            base: self.base.clone().into(),
            token: self.token.clone(),
            http: self.http.clone(),
        })
    }
}

impl Drop for EmbeddedHost {
    fn drop(&mut self) {
        if let Some(stop) = self.stop.take() {
            let _ = stop.send(());
        }
    }
}

fn serve_args(options: &HostOptions) -> Result<ServeArgs> {
    let swift = if options.demo { None } else { swift_vault() };
    let shared = swift.is_some();
    let (provider, vault_namespace, account_data_dir) = if options.demo {
        (vec![Provider::Mock], None, None)
    } else if shared {
        // Shares the standalone CLI's vault, as the Swift app's helper does.
        (Vec::new(), None, None)
    } else {
        // The desktop app keeps its own vault, like the macOS app's `quotio-macos`.
        let namespace = "quotio-desktop"
            .parse()
            .map_err(|error: &str| anyhow!(error))?;
        (Vec::new(), Some(namespace), Some(account_data_dir()?))
    };
    let swift = swift
        .filter(|(bundle, _)| options.adopt_swift.as_ref() == Some(bundle))
        .map(|(_, source)| source);
    Ok(ServeArgs {
        parent_pipe: false,
        listen: SocketAddr::from(([127, 0, 0, 1], 0)),
        provider,
        // Its own settings too, apart from the command-line tool's `config.toml`,
        // unless it shares that tool's vault.
        config: if shared {
            None
        } else {
            Some(project_dirs()?.config_dir().join("host.toml"))
        },
        refresh_interval: None,
        timeout: None,
        no_saved_accounts: options.demo,
        account_vault_namespace: vault_namespace,
        account_data_dir,
        adopt_config: swift.as_ref().and_then(|swift| swift.config.clone()),
        adopt_data_dir: swift.as_ref().map(|swift| swift.data_dir.clone()),
        adopt_vault_namespace: swift.map(|swift| swift.namespace),
        cli_proxy_auth_dir: None,
        cli_proxy_config: (!cfg!(feature = "preview") && !options.demo)
            .then(crate::proxy::config_path),
        manage: true,
        public_url: None,
        allow_origin: Vec::new(),
    })
}

/// Settings the host saves the first time it starts with an empty config. It then
/// tracks every provider, as the macOS app does on first launch.
fn first_run_preferences() -> NativePreferences {
    NativePreferences {
        disabled_providers: Vec::new(),
        disabled_proxy_auth_files: Vec::new(),
        automatically_discover_logins: true,
        quota_history_enabled: true,
        refresh_interval: 600,
    }
}

fn project_dirs() -> Result<directories::ProjectDirs> {
    directories::ProjectDirs::from("app", "Quotio", "Quotio").context("no home directory")
}

fn account_data_dir() -> Result<PathBuf> {
    let dir = project_dirs()?.data_local_dir().join("accounts");
    let mut builder = std::fs::DirBuilder::new();
    builder.recursive(true);
    #[cfg(unix)]
    std::os::unix::fs::DirBuilderExt::mode(&mut builder, 0o700);
    builder.create(&dir)?;
    Ok(dir)
}

/// Mirrors the Swift app: only a Developer ID build signed as the standalone CLI
/// (`dev.quotio.cli`) may use the shared vault; others keep their own.
#[cfg(target_os = "macos")]
pub(crate) fn swift_vault() -> Option<(String, quotio::accounts::adopt::Source)> {
    use security_framework::os::macos::code_signing::{Flags, SecCode, SecRequirement};
    let requirement: SecRequirement = r#"identifier "dev.quotio.cli" and anchor apple generic and certificate 1[field.1.2.840.113635.100.6.2.6] exists"#
        .parse()
        .ok()?;
    SecCode::for_self(Flags::NONE)
        .ok()?
        .check_validity(Flags::NONE, &requirement)
        .ok()?;
    let bundle = objc2_foundation::NSBundle::mainBundle()
        .bundleIdentifier()?
        .to_string();
    // AppIdentity.quotioCLIVaultNamespace and RuntimeIdentity.applicationSupportDirectoryName.
    let production = bundle == "app.bytrong.quotio";
    let namespace = if production {
        "quotio-macos".to_owned()
    } else {
        let digest = ring::digest::digest(&ring::digest::SHA256, bundle.as_bytes());
        let hex: String = digest.as_ref()[..8]
            .iter()
            .map(|byte| format!("{byte:02x}"))
            .collect();
        format!("quotio-macos-{hex}")
    };
    let support = directories::BaseDirs::new()?
        .data_dir()
        .join(if production { "Quotio" } else { &bundle });
    let config = support.join("quotio-cli.toml");
    Some((
        bundle,
        quotio::accounts::adopt::Source {
            namespace: namespace.parse().ok()?,
            data_dir: support.join("QuotioCLI"),
            config: config.is_file().then_some(config),
        },
    ))
}

#[cfg(not(target_os = "macos"))]
pub(crate) fn swift_vault() -> Option<(String, quotio::accounts::adopt::Source)> {
    None
}

/// The Linux vault is AES-encrypted with a key the host reads from
/// `QUOTIO_VAULT_KEY_FILE`. Without one it stays locked, so the app keeps its own
/// key in the config directory, apart from the vault, unless the user set one.
/// ponytail: key file beside the user's data; store it in Secret Service if that matters.
#[cfg(target_os = "linux")]
fn provide_vault_key() -> Result<()> {
    use ring::rand::{SecureRandom, SystemRandom};
    use std::io::Write as _;
    use std::os::unix::fs::{DirBuilderExt as _, OpenOptionsExt as _};
    if std::env::var_os("QUOTIO_VAULT_KEY_FILE").is_some()
        || std::env::var_os("QUOTIO_VAULT_KEY_FD").is_some()
    {
        return Ok(());
    }
    let dir = project_dirs()?.config_dir().to_owned();
    std::fs::DirBuilder::new()
        .recursive(true)
        .mode(0o700)
        .create(&dir)?;
    let path = dir.join("vault.key");
    if !path.exists() {
        // Write the whole key aside, then link it in: a crash never leaves a short
        // key, and a key that already exists is never replaced.
        let temp = dir.join(format!("vault.key.{}", std::process::id()));
        let _ = std::fs::remove_file(&temp);
        let mut key = [0u8; 32];
        SystemRandom::new()
            .fill(&mut key)
            .map_err(|_| anyhow!("no secure random source"))?;
        let mut file = std::fs::OpenOptions::new()
            .write(true)
            .create_new(true)
            .mode(0o600)
            .open(&temp)?;
        file.write_all(&key)?;
        file.sync_all()?;
        let linked = std::fs::hard_link(&temp, &path);
        std::fs::remove_file(&temp)?;
        match linked {
            Err(error) if error.kind() != std::io::ErrorKind::AlreadyExists => {
                return Err(error).context("could not create the vault key");
            }
            _ => {}
        }
    }
    // SAFETY: called from `EmbeddedHost::start` before it starts any thread.
    unsafe { std::env::set_var("QUOTIO_VAULT_KEY_FILE", &path) };
    Ok(())
}

fn random_token() -> Result<String> {
    random_hex::<32>()
}

fn random_hex<const N: usize>() -> Result<String> {
    use ring::rand::{SecureRandom, SystemRandom};
    let mut bytes = [0u8; N];
    SystemRandom::new()
        .fill(&mut bytes)
        .map_err(|_| anyhow!("no secure random source"))?;
    Ok(bytes.iter().map(|b| format!("{b:02x}")).collect())
}

struct LoopbackClient {
    handle: tokio::runtime::Handle,
    base: Arc<str>,
    token: Arc<str>,
    http: reqwest::Client,
}

impl LoopbackClient {
    /// reqwest needs Tokio; run on the host runtime and await the join handle from GPUI.
    fn run<T: Send + 'static>(
        &self,
        work: impl Future<Output = Result<T>> + Send + 'static,
    ) -> BoxFuture<'static, Result<T>> {
        let task = self.handle.spawn(work);
        async move { task.await? }.boxed()
    }
}

impl LoopbackClient {
    fn request(&self, method: Method, path: &str, body: Option<Value>) -> reqwest::RequestBuilder {
        let writes = method != Method::GET;
        let mut request = self
            .http
            .request(method, format!("{}{path}", self.base))
            .bearer_auth(&*self.token);
        if writes && let Ok(key) = random_hex::<16>() {
            request = request.header("Idempotency-Key", key);
        }
        match body {
            Some(body) => request.json(&body),
            None => request,
        }
    }
}

async fn body(response: reqwest::Response) -> Result<Value> {
    let bytes = check(response).await?.bytes().await?;
    Ok(if bytes.is_empty() {
        Value::Null
    } else {
        serde_json::from_slice(&bytes)?
    })
}

impl HostClient for LoopbackClient {
    fn call(
        &self,
        method: Method,
        path: String,
        body: Option<Value>,
    ) -> BoxFuture<'static, Result<Value>> {
        let request = self.request(method, &path, body);
        self.run(async move { self::body(request.send().await?).await })
    }

    fn mutate(
        &self,
        method: Method,
        path: String,
        body: Option<Value>,
    ) -> BoxFuture<'static, Result<Value>> {
        let request = self.request(method, &path, body);
        let poll = {
            let http = self.http.clone();
            let base = self.base.clone();
            let token = self.token.clone();
            move |id: &str| {
                http.get(format!("{base}/v2/operations/{id}"))
                    .bearer_auth(&*token)
            }
        };
        self.run(async move {
            let mut operation = self::body(request.send().await?).await?;
            // Discovery and keychain prompts can take minutes; most writes finish in
            // well under a second.
            let deadline = tokio::time::Instant::now() + Duration::from_secs(300);
            while operation["status"] == "running" {
                if tokio::time::Instant::now() > deadline {
                    bail!(HostError {
                        code: "operation_timeout".into()
                    });
                }
                tokio::time::sleep(Duration::from_millis(250)).await;
                let id = operation["id"].as_str().context("operation without id")?;
                operation = self::body(poll(id).send().await?).await?;
            }
            match operation["status"].as_str() {
                Some("completed") => Ok(operation["result"].take()),
                _ => Err(HostError {
                    code: error_code(&operation)
                        .unwrap_or("operation_failed")
                        .to_owned(),
                }
                .into()),
            }
        })
    }

    fn snapshot(&self) -> BoxFuture<'static, Result<Snapshot>> {
        let request = self
            .http
            .get(format!("{}/v2/snapshot", self.base))
            .bearer_auth(&*self.token);
        self.run(async move {
            let response = check(request.send().await?).await?;
            let snapshot: Snapshot = response.json().await?;
            snapshot.validate().map_err(|code| anyhow!(code))?;
            Ok(snapshot)
        })
    }

    fn refresh(&self, provider: Option<String>) -> BoxFuture<'static, Result<()>> {
        let body = match provider {
            Some(provider) => serde_json::json!({ "providers": [provider] }),
            None => serde_json::json!({}),
        };
        // The host answers at once with an operation; wait until providers are done.
        let done = self.mutate(Method::POST, "/v2/refresh".into(), Some(body));
        async move { done.await.map(drop) }.boxed()
    }
}

/// `reason`, when present, is finer than the `error` older clients read.
fn error_code(body: &Value) -> Option<&str> {
    body["reason"].as_str().or(body["error"].as_str())
}

/// Turn a failed response into the host's error code, e.g. `credential_storage_unavailable`.
async fn check(response: reqwest::Response) -> Result<reqwest::Response> {
    let status = response.status();
    if status.is_success() {
        return Ok(response);
    }
    let body: Value = response.json().await.unwrap_or_default();
    match error_code(&body) {
        Some(code) => Err(HostError { code: code.into() }.into()),
        None => bail!("host returned {status}"),
    }
}

/// Serves a saved snapshot, for design review and screenshots without accounts.
pub struct FixtureClient(pub Snapshot);

impl HostClient for FixtureClient {
    fn snapshot(&self) -> BoxFuture<'static, Result<Snapshot>> {
        let snapshot = self.0.clone();
        async move { Ok(snapshot) }.boxed()
    }

    fn refresh(&self, _provider: Option<String>) -> BoxFuture<'static, Result<()>> {
        async { Ok(()) }.boxed()
    }

    fn call(&self, _: Method, _: String, _: Option<Value>) -> BoxFuture<'static, Result<Value>> {
        async { bail!("changes are not available while showing a fixture") }.boxed()
    }

    fn mutate(&self, _: Method, _: String, _: Option<Value>) -> BoxFuture<'static, Result<Value>> {
        async { bail!("changes are not available while showing a fixture") }.boxed()
    }
}

pub fn load_fixture(path: &std::path::Path) -> Result<Snapshot> {
    let snapshot: Snapshot = serde_json::from_slice(&std::fs::read(path)?)?;
    snapshot.validate().map_err(|code| anyhow!(code))?;
    Ok(snapshot)
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn unavailable_providers_and_rejected_keys_read_differently() {
        let message = |body: Value| {
            HostError {
                code: error_code(&body).unwrap().into(),
            }
            .to_string()
        };
        assert_eq!(
            message(serde_json::json!({"error": "credential_validation_failed"})),
            "the provider did not accept this credential"
        );
        assert_eq!(
            message(serde_json::json!({
                "error": "credential_validation_failed",
                "reason": "provider_unavailable"
            })),
            "Quotio could not check this account with the provider. Check your connection and try again later."
        );
    }
}
