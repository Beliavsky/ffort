#!/usr/bin/env python3
"""Fixed-form CLI contract; GNU equivalence is recorded independently."""
import argparse,json,subprocess,tempfile,unittest
from pathlib import Path
ap=argparse.ArgumentParser();ap.add_argument('--candidate',required=True);ap.add_argument('--report');a=ap.parse_args();C=str(Path(a.candidate).resolve())
def fixed(*lines):return ''.join('      '+s+'\n' for s in lines)
P=fixed('program p','implicit none','integer i','i=42','print *,i','end')
class Fixed(unittest.TestCase):
 def run_case(self,files,flags=(),stdin=''):
  with tempfile.TemporaryDirectory() as d:
   paths=[]
   for name,text in files:
    p=Path(d)/name;p.write_bytes(text.encode('ascii'));paths.append(str(p))
   r=subprocess.run([C,*flags,*paths],input=stdin,text=True,capture_output=True,timeout=30)
   return r,paths
 def good(self,files,out='42',flags=(),stdin=''):
  r,_=self.run_case(files,flags,stdin);self.assertEqual((r.returncode,r.stderr),(0,''));self.assertEqual(r.stdout.split(),out.split())
 def bad(self,text,fragment):
  r,paths=self.run_case([('p.f',text)]);self.assertEqual(r.returncode,1);self.assertIn(fragment,r.stderr);self.assertIn(paths[0]+':',r.stderr);self.assertEqual(r.stdout,'')
 def test_extensions(self):
  for ext in ['f','F','for','FOR','ftn','FtN']:self.good([('p.'+ext,P)])
 def test_force_free(self):self.good([('p.f','program p\nprint *,42\nend\n')],flags=['--free-form'])
 def test_force_fixed(self):self.good([('p.f90',P)],flags=['--fixed-form'])
 def test_aliases(self):
  self.good([('p.f90',P)],flags=['-ffixed-form']);self.good([('p.f','print *,42\nend\n')],flags=['-ffree-form'])
 def test_conflicts(self):
  r,_=self.run_case([('p.f',P)],['--fixed-form','--free-form']);self.assertEqual(r.returncode,1);self.assertIn('Conflicting',r.stderr)
 def test_repeated_form(self):self.good([('p.f90',P)],flags=['--fixed-form','--fixed-form'])
 def test_check(self):self.good([('p.f',P)],out='',flags=['--check'])
 def test_comment_cards(self):self.good([('p.f','C comment\nc comment\n* comment\n! comment\n'+P)])
 def test_inline_literals(self):self.good([('p.f',fixed('program p',"print *, 'a!b&c' ! ignored",'end'))],out='a!b&c')
 def test_continuation(self):self.good([('p.f',fixed('program p','integer i','i=20+')+'C in between\n\n     1 22\n'+fixed('print *,i','end'))])
 def test_col6_zero(self):self.good([('p.f',P.replace('      i=42','     0i=42'))])
 def test_sequence(self):self.good([('p.f','\n'.join(s.ljust(72)+'IGNORED$$' for s in P.splitlines())+'\n')])
 def test_crlf(self):self.good([('p.f',P.replace('\n','\r\n'))])
 def test_label(self):self.good([('p.f',fixed('program p','integer i','i=42','goto 100','i=99')+'  100 continue\n'+fixed('print *,i','end'))])
 def test_mixed(self):
  m=fixed('module m','integer,parameter::n=42','end module')
  self.good([('m.f',m),('p.f90','program p\nuse m\nprint *,n\nend\n')])
 def test_stdin_fixed(self):self.good([],flags=['--fixed-form'],stdin=P)
 def test_free_stdin(self):self.good([],stdin='print *,42\nend\n')
 def test_repl_flag_rejected(self):
  r,_=self.run_case([],['--repl','--fixed-form'],'.quit!\n');self.assertEqual(r.returncode,1);self.assertIn('REPL',r.stderr)
 def test_parser_coordinates(self):
  source=fixed('program p','print *,missing','end');r,paths=self.run_case([('p.f',source)]);q,other=self.run_case([('p.f90',source)]);self.assertEqual(r.returncode,1);self.assertIn(paths[0]+':2:',r.stderr);self.assertEqual(r.stderr.removeprefix(paths[0]),q.stderr.removeprefix(other[0]))
 def test_runtime_coordinates(self):
  r,paths=self.run_case([('p.f',fixed('program p','integer i','print *,i','end'))]);self.assertEqual(r.returncode,2);self.assertIn(paths[0]+':3:',r.stderr)
 def test_tabs(self):self.bad('     \tprogram p\n','without tabs')
 def test_directives(self):
  for card in ['!DEC$ FREEFORM','CDEC$ FREEFORM','*DIR$ FREEFORM','      !DEC$ FREEFORM','      !GCC$ ATTRIBUTES cold :: f','!$OMP PARALLEL']:
   self.bad(card+'\n'+P,'directives')
 def test_debug(self):self.bad('D     print *,42\n','debug/preprocessor')
 def test_hollerith(self):self.bad(fixed('program p','print *,4Htest','end'),'Hollerith')
 def test_embedded_blanks(self):
  self.bad(fixed('program p','inte ger i','end'),'Embedded blanks');self.bad(fixed('program p','integer i','i=1 2','end'),'Embedded blanks')
 def test_split_token(self):self.bad(fixed('program p','integer i','i=1')+'     1 2\n'+fixed('end'),'Split tokens')
 def test_continued_string(self):self.bad(fixed('program p',"print *,'ab")+"     1 cd'\n"+fixed('end'),'character literals')
 def test_crossfile_continuation(self):
  r,_=self.run_case([('a.f',fixed('module m','end module')),('p.f','     1 program p\n'+fixed('end'))]);self.assertEqual(r.returncode,1);self.assertIn('in this file',r.stderr)
 def test_named_loop(self):
  self.good([('p.f',fixed('program p','integer i','i=0','outer: do','i=i+1','if(i==1)cycle outer','exit outer','end do outer','print *,i','end'))],out='2')
r=unittest.TextTestRunner(verbosity=2).run(unittest.defaultTestLoader.loadTestsFromTestCase(Fixed))
if a.report:Path(a.report).write_text(json.dumps({'status':'passed' if r.wasSuccessful() else 'failed','tests':r.testsRun,'failures':len(r.failures),'errors':len(r.errors)},indent=2)+'\n')
raise SystemExit(not r.wasSuccessful())
