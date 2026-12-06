"""Isolated SQL contrasts: minimal schema stub, no real data or native Windows proof."""
import sqlite3
from pathlib import Path

sql = (Path(__file__).resolve().parents[2] / 'src/OutlookActionProjection.sql').read_text(encoding='utf-8')
db = sqlite3.connect(':memory:')
db.row_factory = sqlite3.Row
db.executescript('''CREATE TABLE outlook_revision(instance, message, revision, kind, business_day, occurred_day,
 direction, folder, involvement, party_scope, category, priority, attention, meeting_notice, method,
 config_fingerprint, responsibility, deadline_local, deadline_precision, response_link, response_parent, response_parent_revision,
 PRIMARY KEY(instance,message,revision)); CREATE TABLE outlook_observation(instance,business_day);''')

def add(message, revision=1, **kw):
    values = dict(instance='a', message=message, revision=revision, kind='Created', business_day='2026-12-02',
                  occurred_day='2026-12-01', direction='Received', folder='Inbox', involvement='To', party_scope='Internal',
                  category='OperationalDemand', priority='P2', attention='Alert', meeting_notice='None', method='outlook-rules-2.0',
                  config_fingerprint='a'*64, responsibility='ExplicitRequestEvidence', deadline_local=None,
                  deadline_precision='None', response_link='None', response_parent=None, response_parent_revision=None)
    values.update(kw)
    db.execute('INSERT INTO outlook_revision VALUES('+','.join('?' for _ in values)+')',tuple(values.values()))

def request(message, rev=1, deadline=None, **kw):
    add(message,rev,deadline_local=deadline,deadline_precision='Date' if deadline else 'None',**kw)

def reply(message, rev=1, parent='old', parentrev=1, **kw):
    defaults=dict(direction='Sent', involvement='Sender', category='Informational', responsibility='NotEstablished',
                  response_link='Verified', response_parent=parent, response_parent_revision=parentrev)
    defaults.update(kw)
    add(message,rev,**defaults)

request('old',deadline='03/12/2026')
request('old',2,deadline='07/12/2026',kind='Edited')
reply('response')
reply('response',2,kind='Edited')
reply('response',3,kind='Deleted',response_link='None',response_parent=None,response_parent_revision=None)
reply('other-source',parent='old',parentrev=2,instance='b')
reply('unverified',parent='old',parentrev=2,response_link='Unverified')
request('today',deadline='06/12/2026')
request('deleted')
add('deleted',2,kind='Deleted',category='Deleted',responsibility='NotEstablished')
request('legacy',method='outlook-rules-1.0',responsibility='NotEvaluated')
request('copy',involvement='Cc')
request('notice',meeting_notice='Invite')
request('uncertain',category='Inconclusive',responsibility='NotEstablished')
request('no-date')
request('changed-profile',deadline='04/12/2026')
request('changed-profile',2,deadline='08/12/2026',config_fingerprint='b'*64,kind='Edited')
request('future-occurrence',occurred_day='2026-12-09')
db.executemany('INSERT INTO outlook_observation VALUES(?,?)',[('a','2026-12-06'),('a','2026-12-02'),('b','2026-12-31')])
rows = db.execute(sql,{'instance':'a'}).fetchall()
checks=0

def count(basis,**filters):
    return sum(r['value'] for r in rows if r['basis']==basis and all(r[k]==v for k,v in filters.items()))

def check(condition, label):
    global checks
    if not condition: raise AssertionError(label)
    checks+=1
    print('OK',label)

check(count('History')==17,'all history revisions, no duplicate or foreign instance')
check(count('Current')==10,'latest non-deleted revisions only')
check(count('History',action_state='ResponseObserved')==1,'exact parent revision, duplicate response revisions not multiplied')
check(count('Current',action_state='ResponseObserved')==0,'response to prior revision cannot close latest revision')
check(count('Current',action_state='PotentialAction',deadline_change='ChangedEvidence')==1,'same config changed deadline')
check(count('Current',action_state='PotentialAction',deadline_change='NotCompared',config_fingerprint='b'*64)==1,'profile change not treated as deadline change')
check(count('History',action_state='ResponseObserved',deadline_state='PastCivilDay',age_days=5)==1,'past civil day against observed frontier')
check(count('Current',action_state='PotentialAction',deadline_state='SameCivilDay')==1,'same day never asserted overdue')
check(count('Current',action_state='PotentialAction',deadline_state='NoExplicitDeadline')==2,'no explicit deadline remains separate')
check(count('Current',action_state='PotentialAction',age_days=None)==1,'negative age unknown')
check(count('Current',action_state='NotEvaluated')==1,'legacy not evaluated')
check(count('Current',action_state='Inconclusive')==1,'uncertain classification remains inconclusive')
check(count('Current',action_state='NoActionEvidence')==3,'copy notice and sent not counted as action')
check(count('History',action_state='RemovedRevision')==2 and count('Current',action_state='RemovedRevision')==0,'deletion not resolution')
check(all(r['as_of_day']=='2026-12-06' for r in rows),'no cross-instance frontier')
check(not {'message','response_parent','instance'} & set(rows[0].keys()),'no persisted identity in projection')
check(db.execute(sql,{'instance':'missing'}).fetchall()==[],'empty source')
print('TFI_6C_SQL_OK',checks,sqlite3.sqlite_version)
