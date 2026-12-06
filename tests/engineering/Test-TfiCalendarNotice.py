"""Isolated projection contrasts; SQLite stub, no native Windows or real data."""
import sqlite3
from pathlib import Path

sql = (Path(__file__).resolve().parents[2] / 'src/CalendarNoticeProjection.sql').read_text(encoding='utf-8')
db = sqlite3.connect(':memory:')
db.row_factory = sqlite3.Row
db.executescript('''CREATE TABLE cal_notice(source,delivery,nature,direction,role,attention,PRIMARY KEY(source,delivery));
CREATE TABLE cal_observation(source,delivery,surface,disposition,calendar_key,occurrence,revision);
CREATE TABLE cal_relation(source,delivery,calendar_key,occurrence,evidence);
CREATE TABLE cal_revision(calendar_key,occurrence,revision,kind,PRIMARY KEY(calendar_key,occurrence,revision));''')

def notice(delivery, relations=(), source='shared', surface='TeamsMessage'):
    db.execute('INSERT INTO cal_notice VALUES(?,?,?,?,?,?)',(source,delivery,'Invite','Received','Required','Review'))
    db.execute('INSERT INTO cal_observation VALUES(?,?,?,?,?,?,?)',(source,delivery,surface,'Notice',None,None,None))
    db.execute('INSERT INTO cal_observation VALUES(?,?,?,?,?,?,?)',(source,delivery,surface,'Replay',None,None,None))
    for calendar, occurrence, evidence in relations:
        db.execute('INSERT INTO cal_relation VALUES(?,?,?,?,?)',(source,delivery,calendar,occurrence,evidence))

for occurrence,kind in [('a','Created'),('b','Cancelled'),('c','Deleted'),('d','Updated')]:
    db.execute('INSERT INTO cal_revision VALUES(?,?,?,?)',('cal',occurrence,1,kind))
db.execute('INSERT INTO cal_revision VALUES(?,?,?,?)',('cal','a',2,'Updated'))
db.execute('INSERT INTO cal_revision VALUES(?,?,?,?)',('other','a',1,'Deleted'))
db.execute('INSERT INTO cal_observation VALUES(?,?,?,?,?,?,?)',('shared','conflict','TeamsAgenda','Conflict','cal','d',1))
notice('stable',[('cal','a','Stable')])
notice('cancel',[('cal','b','Stable')])
notice('delete',[('cal','c','Stable')])
notice('conflict',[('cal','d','Stable')])
notice('missing',[('cal','missing','Stable')])
notice('ambiguous',[('cal','a','Contextual'),('cal','b','Contextual')])
notice('contradiction',[('cal','a','Stable'),('cal','b','Contradictory')])
notice('context',[('cal','a','Contextual')])
notice('unknown',[('cal','missing','Unknown')])
notice('none')
notice('stable',[('other','a','Stable')],source='independent',surface='OutlookEmail')
rows=db.execute(sql,{'shared':'shared','independent':''}).fetchall()
checks=0

def count(field='notices', **filters):
    return sum(r[field] for r in rows if all(r[k]==v for k,v in filters.items()))

def check(condition,label):
    global checks
    if not condition: raise AssertionError(label)
    checks+=1
    print('OK',label)

check(count()==10,'one confirmed notice, no replay or other source')
check(count('candidates')==11,'separate candidate denominator')
check(count(relation_state='StableObserved')==5,'stable historical evidence')
for state in ['TargetObserved','TargetCancelled','TargetDeleted','TargetConflict','TargetUnknown']:
    check(count(target_state=state)==1,state)
check(count(relation_state='MultipleCandidates',target_state='NotEstablished')==1,'multiple candidates not merged')
check(count(relation_state='Contradictory',target_state='NotEstablished')==1,'contradiction overrides stable')
check(count(relation_state='ContextualOnly',target_state='NotEstablished')==1,'context is not identity')
check(count(relation_state='Unknown')==1 and count(relation_state='NoCandidate')==1,'unknown distinct from absent')
check(not {'source','delivery','calendar_key','occurrence'} & set(rows[0].keys()),'no internal identities in projection')
rows=db.execute(sql,{'shared':'shared','independent':'independent'}).fetchall()
check(count()==11 and count(surface='OutlookEmail',target_state='TargetDeleted')==1,'distinct calendar identity and surface')
check(db.execute(sql,{'shared':'','independent':''}).fetchall()==[],'empty sources')
print('TFI_6D_SQL_OK',checks,sqlite3.sqlite_version)
