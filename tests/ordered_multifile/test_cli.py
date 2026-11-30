#!/usr/bin/env python3
"""Ordered source bundles preserve physical file boundaries and diagnostics."""
import argparse,json,subprocess,tempfile,unittest
from pathlib import Path
ap=argparse.ArgumentParser();ap.add_argument('--candidate',required=True);ap.add_argument('--report');opts=ap.parse_args()
C=str(Path(opts.candidate).resolve())
M='module m\nimplicit none\ninteger,parameter::n=7\nend module m\n'
P='program p\nuse m\nimplicit none\nprint *,n\nend program p\n'
class OrderedFiles(unittest.TestCase):
 def invoke(self,files,extra=(),stdin=''):
  with tempfile.TemporaryDirectory() as d:
   paths=[]
   for name,text in files:
    path=Path(d)/name
    if text is not None:path.write_bytes(text.encode('ascii'))
    paths.append(str(path))
   p=subprocess.run([C,*extra,*paths],input=stdin,text=True,capture_output=True,timeout=30)
   return p,paths
 def test_ordered_run(self):
  p,_=self.invoke([('m.f90',M),('p.f90',P)]);self.assertEqual((p.returncode,p.stderr),(0,''));self.assertEqual(p.stdout.split(),['7'])
 def test_ordered_check(self):
  p,_=self.invoke([('m.f90',M),('p.f90',P)],['--check']);self.assertEqual((p.returncode,p.stdout,p.stderr),(0,'',''))
 def test_three_dependencies(self):
  b='module b\nuse m\nimplicit none\ninteger,parameter::k=n+1\nend module b\n'
  p,_=self.invoke([('m.f90',M),('b.f90',b),('p.f90','program p\nuse b\nprint *,k\nend\n')]);self.assertEqual(p.returncode,0,p.stderr);self.assertEqual(p.stdout.split(),['8'])
 def test_standalone_unit_between_modules(self):
  ext='subroutine bump(x)\ninteger,intent(inout)::x\nx=x+3\nend subroutine\n'
  b='module b\nuse m\nimplicit none\ninteger,parameter::k=n+1\nend module b\n'
  main='program p\nuse b\nimplicit none\ninteger::x\nx=k\ncall bump(x)\nprint *,x\nend program\n'
  files=[('m.f90',M),('external.f90',ext),('b.f90',b),('p.f90',main)]
  p,_=self.invoke(files);self.assertEqual((p.returncode,p.stderr),(0,''));self.assertEqual(p.stdout.split(),['11'])
  p,_=self.invoke(files,['--check']);self.assertEqual((p.returncode,p.stdout,p.stderr),(0,'',''))
  p,paths=self.invoke([files[1],files[2],files[0],files[3]])
  self.assertNotEqual(p.returncode,0);self.assertIn(paths[1]+':2:',p.stderr)
  self.assertEqual(p.stdout,'')
 def test_wrong_order(self):
  p,paths=self.invoke([('p.f90',P),('m.f90',M)]);self.assertNotEqual(p.returncode,0);self.assertIn(paths[0]+':2:',p.stderr);self.assertEqual(p.stdout,'')
 def test_local_parser_line(self):
  p,paths=self.invoke([('m.f90',M),('p.f90','program p\nuse m\nprint *,missing\nend\n')]);self.assertNotEqual(p.returncode,0);self.assertIn(paths[1]+':3:',p.stderr)
 def test_vendor_location(self):
  source='program main\nimplicit none\nprint "(a)",labels()\ncontains\npure function labels() result(a)\ncharacter(2)::a(1)\nwrite(a(1),"(i2.2)")7\nend function\nend program\n'
  p,paths=self.invoke([('m.f90',M),('vendor.f90',source)]);self.assertEqual(p.returncode,1);self.assertIn(paths[1]+':7:1:',p.stderr);self.assertIn('FortFront rejected the source',p.stderr);self.assertEqual(p.stdout,'')
 def test_main_program_name_with_trailing_file(self):
  source='program p\ncharacter(4096)::name\ncall get_command_argument(0,name)\nprint "(a)",trim(name)\nend\n'
  p,paths=self.invoke([('m.f90',M),('actual main.f90',source),('trailing.f90','! comment')]);self.assertEqual(p.returncode,0,p.stderr);self.assertEqual(p.stdout.strip(),paths[1])
 def test_local_runtime_line(self):
  p,paths=self.invoke([('m.f90',M),('p.f90','program p\nuse m\ninteger::x\nprint *,x\nend\n')]);self.assertEqual(p.returncode,2);self.assertIn(paths[1]+':4:',p.stderr)
 def test_runtime_module_location(self):
  m='module m\ncontains\ninteger function f()\ninteger::x\nf=x\nend function\nend module\n'
  p,paths=self.invoke([('m.f90',m),('p.f90','program p\nuse m\nprint *,f()\nend\n')]);self.assertEqual(p.returncode,2);self.assertIn(paths[0]+':5:',p.stderr)
 def test_missing_file(self):
  p,paths=self.invoke([('m.f90',M),('missing.f90',None)]);self.assertEqual(p.returncode,1);self.assertIn(paths[1]+':0:0:',p.stderr)
 def test_no_newline_comment(self):
  p,_=self.invoke([('m.f90',M+'! trailing comment'),('p.f90',P)]);self.assertEqual(p.returncode,0,p.stderr);self.assertEqual(p.stdout.split(),['7'])
 def test_crlf_and_spaces(self):
  p,_=self.invoke([('module space.f90',M.replace('\n','\r\n')),('main space.f90',P.replace('\n','\r\n'))]);self.assertEqual(p.returncode,0,p.stderr)
 def test_unclosed_literal(self):
  p,paths=self.invoke([('m.f90','module m\ncharacter(5)::s="oops'),('p.f90','"\nend module\nprogram p\nend\n')]);self.assertEqual(p.returncode,1);self.assertIn(paths[0]+':2:',p.stderr);self.assertIn('Unterminated',p.stderr)
 def test_trailing_continuations(self):
  for suffix in ['&','&\n','& ! comment\n\n! last\n']:
   p,paths=self.invoke([('m.f90','module m\ninteger::x '+suffix),('p.f90','\nend module\nprogram p\nend\n')]);self.assertEqual(p.returncode,1);self.assertIn(paths[0]+':',p.stderr);self.assertIn('Continuation',p.stderr)
 def test_split_module(self):
  p,paths=self.invoke([('a.f90','module m\ninteger::n\n'),('b.f90','end module\nprogram p\nend\n')]);self.assertEqual(p.returncode,1);self.assertIn(paths[1]+':1:1:',p.stderr);self.assertIn('crosses',p.stderr)
 def test_split_main(self):
  p,paths=self.invoke([('a.f90','program p\n'),('b.f90','print *,1\nend\n')]);self.assertEqual(p.returncode,1);self.assertIn(paths[1]+':1:1:',p.stderr);self.assertEqual(p.stdout,'')
 def test_empty_files(self):
  p,_=self.invoke([('empty.f90',''),('m.f90',M),('comment.f90','! harmless'),('p.f90',P),('last.f90','')]);self.assertEqual(p.returncode,0,p.stderr)
 def test_duplicate_main(self):
  p,paths=self.invoke([('a.f90','program p\nend\n'),('b.f90','program q\nend\n')]);self.assertEqual(p.returncode,1);self.assertIn(paths[1]+':1:',p.stderr)
 def test_stdin_unchanged(self):
  p,_=self.invoke([],stdin='program p\nprint *,9\nend\n');self.assertEqual(p.returncode,0,p.stderr);self.assertEqual(p.stdout.split(),['9'])
 def test_repl_explicit(self):
  p,_=self.invoke([],['--repl','--nologo','--prompt',''],stdin='integer::i\ni=3\ni\n.quit!\n');self.assertEqual(p.returncode,0,p.stderr);self.assertEqual(p.stdout.split(),['3'])
 def test_repl_files_rejected(self):
  p,_=self.invoke([('m.f90',M),('p.f90',P)],['--repl']);self.assertEqual(p.returncode,1);self.assertIn('REPL does not accept',p.stderr)
 def test_count_cap(self):
  p,_=self.invoke([(f'e{i}.f90','') for i in range(65)]);self.assertEqual(p.returncode,1);self.assertIn('64',p.stderr)
 def test_aggregate_cap(self):
  text=('!'+('x'*98)+'\n')*7000
  p,_=self.invoke([('a.f90',text),('b.f90',text),('c.f90',text)]);self.assertEqual(p.returncode,1);self.assertIn('Combined source exceeds 2097152-byte limit',p.stderr)
result=unittest.TextTestRunner(verbosity=2).run(unittest.defaultTestLoader.loadTestsFromTestCase(OrderedFiles))
if opts.report:Path(opts.report).write_text(json.dumps({'status':'passed' if result.wasSuccessful() else 'failed','tests':result.testsRun,'failures':len(result.failures),'errors':len(result.errors)},indent=2)+'\n')
raise SystemExit(not result.wasSuccessful())
