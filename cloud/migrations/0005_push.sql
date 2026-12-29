-- No historic notifications are sent when an installation is first registered.
CREATE TABLE IF NOT EXISTS push_devices(
 device TEXT PRIMARY KEY, installation TEXT NOT NULL UNIQUE,
 session TEXT NOT NULL REFERENCES sessions(digest) ON DELETE CASCADE,
 choices TEXT NOT NULL, updated INTEGER NOT NULL
);
CREATE INDEX IF NOT EXISTS push_session ON push_devices(session);
CREATE TABLE IF NOT EXISTS notices(
 id TEXT PRIMARY KEY, kind TEXT NOT NULL, title TEXT NOT NULL, body TEXT NOT NULL,
 plan TEXT, part INTEGER, members INTEGER NOT NULL DEFAULT 0,
 recipient TEXT REFERENCES readers(id) ON DELETE CASCADE,
 actor TEXT REFERENCES readers(id) ON DELETE CASCADE,
 benefit TEXT REFERENCES benefits(id) ON DELETE CASCADE,
 created INTEGER NOT NULL
);
CREATE INDEX IF NOT EXISTS notice_date ON notices(created DESC);
CREATE INDEX IF NOT EXISTS notice_benefit ON notices(benefit);
CREATE TABLE IF NOT EXISTS push_queue(
 notice TEXT NOT NULL REFERENCES notices(id) ON DELETE CASCADE,
 device TEXT NOT NULL REFERENCES push_devices(device) ON DELETE CASCADE,
 due INTEGER NOT NULL, attempts INTEGER NOT NULL DEFAULT 0,
 PRIMARY KEY(notice,device)
);
CREATE INDEX IF NOT EXISTS push_due ON push_queue(due);
CREATE TRIGGER IF NOT EXISTS notice_queue AFTER INSERT ON notices BEGIN
 INSERT OR IGNORE INTO push_queue(notice,device,due)
 SELECT NEW.id,d.device,NEW.created FROM push_devices d JOIN sessions s ON s.digest=d.session
 WHERE s.expires>NEW.created AND instr(d.choices,','||NEW.kind||',')>0
 AND (NEW.recipient IS NULL OR s.reader=NEW.recipient)
 AND (NEW.members=0 OR EXISTS(SELECT 1 FROM members m WHERE m.plan=NEW.plan AND m.reader=s.reader AND m.joined<=NEW.created))
 AND (NEW.actor IS NULL OR (s.reader<>NEW.actor AND NOT EXISTS(SELECT 1 FROM blocks b WHERE
 (b.reader=NEW.actor AND b.blocked=s.reader) OR (b.blocked=NEW.actor AND b.reader=s.reader))));
END;
CREATE TRIGGER IF NOT EXISTS notice_plan AFTER INSERT ON plans BEGIN
 INSERT OR IGNORE INTO notices(id,kind,title,body,plan,created)
 SELECT 'plan:'||NEW.id,'plans','مجلس قراءة جديد',title||' · يبدأ '||NEW.start,NEW.id,NEW.created FROM selections WHERE id=NEW.id;
END;
CREATE TRIGGER IF NOT EXISTS notice_cancel BEFORE DELETE ON plans BEGIN
 DELETE FROM notices WHERE plan=OLD.id;
 INSERT OR IGNORE INTO notices(id,kind,title,body,created)
 SELECT 'cancel:'||OLD.id,'plans','أُلغي موعد المجلس',title,unixepoch()*1000 FROM selections WHERE id=OLD.id;
END;
CREATE TRIGGER IF NOT EXISTS notice_reply AFTER INSERT ON benefits WHEN NEW.parent IS NOT NULL BEGIN
 INSERT OR IGNORE INTO notices(id,kind,title,body,plan,part,members,recipient,actor,benefit,created)
 SELECT 'reply:'||NEW.id,'replies','ردّ جديد على فائدتك',s.title||' · الوِرد '||(NEW.part+1),NEW.plan,NEW.part,1,b.reader,NEW.reader,NEW.id,NEW.created
 FROM benefits b JOIN selections s ON s.id=NEW.plan WHERE b.id=NEW.parent AND b.reader<>NEW.reader;
END;
CREATE TRIGGER IF NOT EXISTS notice_thanks AFTER INSERT ON thanks BEGIN
 INSERT OR IGNORE INTO notices(id,kind,title,body,plan,part,members,recipient,actor,benefit,created)
 SELECT 'thanks:'||NEW.benefit||':'||NEW.reader,'thanks','شكرك قارئ على مشاركتك',s.title||' · الوِرد '||(b.part+1),b.plan,b.part,1,b.reader,NEW.reader,b.id,
 CAST((julianday('now')-2440587.5)*86400000 AS INTEGER)+1
 FROM benefits b JOIN selections s ON s.id=b.plan WHERE b.id=NEW.benefit AND b.reader<>NEW.reader;
END;
CREATE TRIGGER IF NOT EXISTS notice_unthank AFTER DELETE ON thanks BEGIN
 DELETE FROM push_queue WHERE notice='thanks:'||OLD.benefit||':'||OLD.reader;
END;
