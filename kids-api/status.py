"""Что лежит на сервере: текущее состояние iPad и резервные копии.
Запуск на сервере: docker compose exec kids-api python status.py"""
import json
import sqlite3
from datetime import datetime

from app import DB, _brief

c = sqlite3.connect(DB)
kv = dict(c.execute("select k,v from kv").fetchall())
st = json.loads(kv.get("state", "null"))
upd = json.loads(kv.get("updated", "0") or "0")
print("Сейчас на сервере:", datetime.fromtimestamp(upd / 1000).strftime("%d.%m %H:%M") if upd else "—", _brief(st))
c.execute("create table if not exists snap(id text primary key, ts real, state text)")
for i, ts, x in c.execute("select id,ts,state from snap order by ts desc"):
    print("Копия", i, datetime.fromtimestamp(ts).strftime("%d.%m %H:%M"), _brief(json.loads(x)))
n = c.execute("select count(*) from cmd").fetchone()[0]
print("Действий мамы в истории:", n)
