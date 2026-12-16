-- The reading circle: who joined, what each has done, what they wrote, and every point with its reason.
CREATE TABLE files (
  id TEXT PRIMARY KEY, reader TEXT NOT NULL REFERENCES readers(id) ON DELETE CASCADE,
  size INTEGER NOT NULL, created INTEGER NOT NULL
);
CREATE TABLE members (
  plan TEXT NOT NULL REFERENCES plans(id) ON DELETE CASCADE,
  reader TEXT NOT NULL REFERENCES readers(id) ON DELETE CASCADE,
  joined INTEGER NOT NULL, PRIMARY KEY(plan,reader)
);
CREATE INDEX members_by_reader ON members(reader);
CREATE TABLE wards (
  plan TEXT NOT NULL, reader TEXT NOT NULL, part INTEGER NOT NULL, done INTEGER NOT NULL, choice INTEGER,
  PRIMARY KEY(plan,reader,part), FOREIGN KEY(plan,reader) REFERENCES members(plan,reader) ON DELETE CASCADE
);
CREATE TABLE questions (
  plan TEXT NOT NULL REFERENCES plans(id) ON DELETE CASCADE, part INTEGER NOT NULL,
  body TEXT NOT NULL, created INTEGER NOT NULL, PRIMARY KEY(plan,part)
);
CREATE TABLE benefits (
  id TEXT PRIMARY KEY, plan TEXT NOT NULL REFERENCES plans(id) ON DELETE CASCADE, part INTEGER NOT NULL,
  reader TEXT NOT NULL REFERENCES readers(id) ON DELETE CASCADE,
  parent TEXT REFERENCES benefits(id) ON DELETE CASCADE, body TEXT NOT NULL, created INTEGER NOT NULL
);
CREATE INDEX benefits_by_part ON benefits(plan,part,created);
CREATE INDEX benefits_by_parent ON benefits(parent);
CREATE TABLE thanks (
  benefit TEXT NOT NULL REFERENCES benefits(id) ON DELETE CASCADE,
  reader TEXT NOT NULL REFERENCES readers(id) ON DELETE CASCADE, PRIMARY KEY(benefit,reader)
);
CREATE TABLE benefit_reports (
  benefit TEXT NOT NULL REFERENCES benefits(id) ON DELETE CASCADE,
  reader TEXT NOT NULL REFERENCES readers(id) ON DELETE CASCADE, PRIMARY KEY(benefit,reader)
);
CREATE TABLE points (
  plan TEXT NOT NULL, reader TEXT NOT NULL, reason TEXT NOT NULL, value INTEGER NOT NULL,
  PRIMARY KEY(plan,reader,reason), FOREIGN KEY(plan,reader) REFERENCES members(plan,reader) ON DELETE CASCADE
);
