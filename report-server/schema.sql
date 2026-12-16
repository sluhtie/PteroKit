-- Error reports sent by pterokit.sh after a failed run (docs/error-reports.md).
-- No IP address or other personal data is stored. Rows older than 90 days are deleted every day.
CREATE TABLE IF NOT EXISTS reports (
    id           TEXT PRIMARY KEY,
    created_at   TEXT NOT NULL DEFAULT (datetime('now')),
    pterokit     TEXT NOT NULL,
    command      TEXT NOT NULL,
    target       TEXT,
    stage        TEXT,
    exit_code    INTEGER,
    line         INTEGER,
    os           TEXT,
    arch         TEXT,
    panel        TEXT,
    panel_target TEXT,
    wings        TEXT,
    php          TEXT,
    webserver    TEXT,
    message      TEXT NOT NULL,
    log          TEXT
);
CREATE INDEX IF NOT EXISTS reports_created_at ON reports (created_at);
