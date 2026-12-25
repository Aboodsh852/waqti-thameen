CREATE TABLE IF NOT EXISTS answers(id TEXT PRIMARY KEY, made INTEGER NOT NULL, body TEXT NOT NULL, ask TEXT NOT NULL DEFAULT '', grade INTEGER NOT NULL DEFAULT 1, hits INTEGER NOT NULL DEFAULT 1);
CREATE INDEX IF NOT EXISTS answers_made ON answers(made);
CREATE INDEX IF NOT EXISTS answers_hits ON answers(grade, hits);
CREATE TABLE IF NOT EXISTS uses(day TEXT NOT NULL, who TEXT NOT NULL, n INTEGER NOT NULL, PRIMARY KEY(day, who));
-- An answer that readers reported: the question, what was shown and why. «who» differs from question to question, so it leads to no one.
CREATE TABLE IF NOT EXISTS flags(id TEXT NOT NULL, who TEXT NOT NULL, made INTEGER NOT NULL, reason TEXT NOT NULL, q TEXT NOT NULL, lead TEXT NOT NULL, PRIMARY KEY(id, who));
