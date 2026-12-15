CREATE TABLE administrators (
  reader TEXT PRIMARY KEY REFERENCES readers(id) ON DELETE RESTRICT,
  granted INTEGER NOT NULL
);
CREATE TABLE plans (
  id TEXT PRIMARY KEY REFERENCES selections(id) ON DELETE RESTRICT,
  start TEXT NOT NULL UNIQUE,
  first_page INTEGER NOT NULL CHECK(first_page >= 1),
  last_page INTEGER NOT NULL CHECK(last_page >= first_page),
  pdf_id TEXT NOT NULL,
  prompt TEXT NOT NULL,
  created_by TEXT NOT NULL REFERENCES administrators(reader),
  created INTEGER NOT NULL
);
CREATE TABLE usage_summary (
  reader TEXT PRIMARY KEY REFERENCES readers(id) ON DELETE CASCADE,
  activity TEXT, minutes INTEGER NOT NULL, completed INTEGER NOT NULL,
  read_count INTEGER NOT NULL
);
CREATE INDEX summary_date ON usage_summary(activity);
