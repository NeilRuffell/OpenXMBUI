//! Finds out whether the desktop is locked. Nobody may control an app then.

use std::{env, sync::mpsc::Sender, time::Duration};

use zbus::{proxy, zvariant::OwnedObjectPath, Connection};

const CHECK_INTERVAL: Duration = Duration::from_millis(500);

#[proxy(
    interface = "org.freedesktop.login1.Manager",
    default_service = "org.freedesktop.login1",
    default_path = "/org/freedesktop/login1"
)]
trait Manager {
    fn get_session(&self, id: &str) -> zbus::Result<OwnedObjectPath>;
}

#[proxy(
    interface = "org.freedesktop.login1.Session",
    default_service = "org.freedesktop.login1"
)]
trait Session {
    #[zbus(property)]
    fn locked_hint(&self) -> zbus::Result<bool>;
}

/// Report changes until the task is aborted
pub async fn watch(tx: Sender<bool>) {
    if let Err(e) = try_watch(&tx).await {
        log::warn!("Unable to find out whether the desktop is locked: {e}");
    }
}

/// The property is cached, and the login manager tells when it changes
async fn try_watch(tx: &Sender<bool>) -> zbus::Result<()> {
    let id = env::var("XDG_SESSION_ID").unwrap_or_else(|_| "auto".into());
    let conn = Connection::system().await?;
    let path = ManagerProxy::new(&conn).await?.get_session(&id).await?;
    let session = SessionProxy::builder(&conn).path(path)?.build().await?;
    let mut was_locked = false;
    loop {
        let is_locked = session.locked_hint().await?;
        if is_locked != was_locked && tx.send(is_locked).is_err() {
            return Ok(());
        }
        was_locked = is_locked;
        tokio::time::sleep(CHECK_INTERVAL).await;
    }
}
