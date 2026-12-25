-- What both stores ask of an app where readers write to one another: blocking, and stopping one who abuses.
CREATE TABLE blocks (
  reader TEXT NOT NULL REFERENCES readers(id) ON DELETE CASCADE,
  blocked TEXT NOT NULL REFERENCES readers(id) ON DELETE CASCADE,
  created INTEGER NOT NULL, PRIMARY KEY(reader,blocked)
);
CREATE TABLE muted (
  reader TEXT PRIMARY KEY REFERENCES readers(id) ON DELETE CASCADE, created INTEGER NOT NULL
);
