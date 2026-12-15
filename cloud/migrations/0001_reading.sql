CREATE TABLE readers (
  id TEXT PRIMARY KEY, handle TEXT NOT NULL, identifier TEXT UNIQUE NOT NULL,
  salt TEXT NOT NULL, verifier TEXT NOT NULL, joined INTEGER NOT NULL
);
CREATE TABLE sessions (
  digest TEXT PRIMARY KEY, reader TEXT NOT NULL REFERENCES readers(id) ON DELETE CASCADE,
  expires INTEGER NOT NULL
);
CREATE INDEX sessions_by_reader ON sessions(reader);
CREATE TABLE shelves (
  reader TEXT PRIMARY KEY REFERENCES readers(id) ON DELETE CASCADE,
  version INTEGER NOT NULL, payload TEXT NOT NULL
);
CREATE TABLE posts (
  id TEXT PRIMARY KEY, reader TEXT NOT NULL REFERENCES readers(id) ON DELETE CASCADE,
  book TEXT NOT NULL, title TEXT NOT NULL, stars INTEGER NOT NULL CHECK(stars BETWEEN 0 AND 5),
  body TEXT NOT NULL, created INTEGER NOT NULL
);
CREATE INDEX posts_by_book ON posts(book,created DESC);
CREATE INDEX posts_by_date ON posts(created DESC);
CREATE TABLE reports (
  reader TEXT NOT NULL REFERENCES readers(id) ON DELETE CASCADE,
  post TEXT NOT NULL REFERENCES posts(id) ON DELETE CASCADE, PRIMARY KEY(reader,post)
);
CREATE TABLE scores (
  reader TEXT NOT NULL REFERENCES readers(id) ON DELETE CASCADE,
  day TEXT NOT NULL, score INTEGER NOT NULL, PRIMARY KEY(reader, day)
);
CREATE TABLE quotas (bucket TEXT PRIMARY KEY, tally INTEGER NOT NULL, expires INTEGER NOT NULL);
CREATE INDEX quotas_expiry ON quotas(expires);
CREATE TABLE selections (id TEXT PRIMARY KEY,title TEXT NOT NULL, author TEXT NOT NULL,period TEXT NOT NULL,parts INTEGER NOT NULL,source TEXT NOT NULL);
INSERT INTO selections VALUES ('club-nuqta','نقطة تفتيش','محمد الحضيف','2026-11',7,'https://t.me/Waqti_th');
