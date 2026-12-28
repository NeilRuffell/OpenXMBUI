//! Follows the launch of a game in the log of the client. It is the only place that tells
//! whether Steam waits for an answer of the user, independent of the language.

use std::{
    env,
    fs::{self, File},
    io::{Read, Seek, SeekFrom},
    path::PathBuf,
    time::{Duration, Instant},
};

/// Steam continues with these steps by itself, but logs them like questions
const PROGRESS: [&str; 2] = ["ProcessingShaderCache", "CreatingProcess"];
/// Steam looks for reasons to ask something here, which takes a few seconds
const SLOW_STEP: &str = "ShowInterstitials";
const SLOW_ANSWER_TIME: Duration = Duration::from_secs(8);
/// Steam answers most other questions itself at once
const ANSWER_TIME: Duration = Duration::from_secs(1);
/// Without any step after this time, Steam may want the user to log in
const START_TIME: Duration = Duration::from_secs(20);

pub struct Launch {
    path: PathBuf,
    position: u64,
    /// Beginning of the lines about this game
    prefix: String,
    started: Instant,
    has_begun: bool,
    /// When the user has to answer
    question: Option<Instant>,
    question_count: usize,
    error: Option<String>,
    /// The number that Steam has given to this launch
    action: Option<String>,
    is_replaced: bool,
    completed: Option<Instant>,
}

impl Launch {
    /// Follow a launch from the given position in the log, see [`Launch::position`]
    pub fn follow(app_id: u32, position: u64) -> Self {
        Self {
            path: log_path(),
            position,
            prefix: format!("GameAction [AppID {app_id}, ActionID "),
            started: Instant::now(),
            has_begun: false,
            question: None,
            question_count: 0,
            error: None,
            action: None,
            is_replaced: false,
            completed: None,
        }
    }

    /// Returns the current end of the log. A launch that begins later is found from there.
    pub fn position() -> u64 {
        fs::metadata(log_path()).map_or(0, |data| data.len())
    }

    pub fn update(&mut self) {
        for line in self.read_lines() {
            self.handle_line(&line);
        }
    }

    /// Returns true if Steam has a question, which it may still answer itself
    pub fn has_question(&self) -> bool {
        self.question.is_some() || self.is_stuck()
    }

    /// Changes with each question
    pub fn question_count(&self) -> usize {
        self.question_count
    }

    /// Returns for how long Steam has been waiting for the user, if it does
    pub fn waiting_time(&self) -> Option<Duration> {
        if self.is_stuck() {
            return Some(self.started.elapsed());
        }
        self.question.and_then(|time| Instant::now().checked_duration_since(time))
    }

    /// Returns for how long the launch has been complete. The game exists before that.
    pub fn completed_time(&self) -> Option<Duration> {
        self.completed.map(|time| time.elapsed())
    }

    /// Returns true if the game was launched once more by something else
    pub fn is_replaced(&self) -> bool {
        self.is_replaced
    }

    fn is_stuck(&self) -> bool {
        !self.has_begun && self.started.elapsed() > START_TIME
    }

    /// Returns the reason if Steam gave up
    pub fn error(&self) -> Option<&str> {
        self.error.as_deref()
    }

    fn read_lines(&mut self) -> Vec<String> {
        let mut data = vec![];
        let _ = File::open(&self.path).and_then(|mut file| {
            // Steam starts a new file when this one is too large
            if file.metadata()?.len() < self.position {
                self.position = 0;
            }
            file.seek(SeekFrom::Start(self.position))?;
            file.read_to_end(&mut data)
        });
        // The last line may be incomplete
        let end = data.iter().rposition(|byte| *byte == b'\n').map_or(0, |index| index + 1);
        self.position += end as u64;
        String::from_utf8_lossy(&data[..end]).lines().map(str::to_string).collect()
    }

    fn handle_line(&mut self, line: &str) {
        let Some((_, action)) = line.split_once(&self.prefix) else {
            return;
        };
        let id = action.split(']').next().unwrap_or_default();
        self.is_replaced |= self.action.as_deref().is_some_and(|current| current != id);
        self.action = Some(id.to_string());
        self.has_begun = true;
        self.question = None;
        let is_completed = action.contains(" changed task to Completed ");
        self.completed = is_completed.then(Instant::now);
        if let Some((_, question)) = action.split_once(" waiting for user response to ") {
            let is_progress = PROGRESS.iter().any(|step| question.starts_with(step));
            let is_slow = question.starts_with(SLOW_STEP);
            let answer_time = if is_slow { SLOW_ANSWER_TIME } else { ANSWER_TIME };
            self.question_count += 1;
            self.question = (!is_progress).then(|| Instant::now() + answer_time);
        }
        if let Some((_, error)) = action.split_once(" failed with ") {
            self.question_count += 1;
            self.question = Some(Instant::now());
            self.error = Some(error.split(' ').next().unwrap_or_default().to_string());
        }
    }
}

fn log_path() -> PathBuf {
    let home = PathBuf::from(env::var_os("HOME").unwrap_or_default());
    home.join(".steam/steam/logs/console_log.txt")
}

#[cfg(test)]
mod tests {
    use super::*;

    const SHORTCUT: u32 = 3_000_000_001;

    fn follow(lines: &[&str]) -> Launch {
        let mut launch = Launch::follow(SHORTCUT, 0);
        for line in lines {
            launch.handle_line(&format!("[2026-01-01 00:00:00] GameAction [AppID {line}"));
        }
        launch
    }

    #[test]
    fn follows_shortcuts_without_a_question() {
        let launch = follow(&[
            "3000000001, ActionID 1] : LaunchApp changed task to ShowInterstitials with \"\"",
            "3000000001, ActionID 1] : LaunchApp waiting for user response to CreatingProcess \"\"",
        ]);
        assert!(launch.has_begun);
        assert!(!launch.has_question());
        assert!(launch.completed_time().is_none());
        assert_eq!(launch.error(), None);
    }

    #[test]
    fn reports_errors_of_shortcuts() {
        let launch = follow(&["3000000001, ActionID 1] : LaunchApp failed with AppError_53 with \"\""]);
        assert!(launch.has_question());
        assert_eq!(launch.error(), Some("AppError_53"));
    }

    #[test]
    fn ignores_other_games() {
        let launch = follow(&["300000000, ActionID 1] : LaunchApp failed with AppError_53 with \"\""]);
        assert!(!launch.has_begun);
        assert_eq!(launch.error(), None);
    }

    #[test]
    fn notices_the_end_and_another_launch() {
        let mut lines = vec!["3000000001, ActionID 1] : LaunchApp changed task to Completed with \"\""];
        let launch = follow(&lines);
        assert!(launch.completed_time().is_some());
        assert!(!launch.is_replaced());

        lines.push("3000000001, ActionID 2] : LaunchApp changed task to ProcessingShaderCache with \"\"");
        let launch = follow(&lines);
        assert!(launch.completed_time().is_none());
        assert!(launch.is_replaced());
    }
}
