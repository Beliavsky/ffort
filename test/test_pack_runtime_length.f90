! SPDX-License-Identifier: MIT
program test_pack_runtime_length
 use, intrinsic::iso_fortran_env,only:int64
 use fi_ir
 use fi_parser,only:parse_subset
 use fi_frontend,only:verify_frontend
 use fi_runtime,only:execute_program
 implicit none
 character(*),parameter::nl=new_line('a')
 type(program_t)::p,bad,healthy
 type(diagnostic_t)::d
 character(:),allocatable::source,body
 integer::checks=0,k=0,j,root,a,v
 body='character(len=:),allocatable::a(:),r(:)'//nl// &
  "a=['aa','bb','cc']"//nl//'call probe(a)'//nl// &
  'r=pack(a,[.true.,.false.,.true.])'//nl// &
  "if(size(r)/=2.or.len(r)/=2.or.r(2)/='cc')error stop 1"//nl// &
  "a=['long','tail','zzzz']"//nl//'call probe(a)'//nl// &
  'r=pack(a,[.false.,.true.,.true.])'//nl// &
  "if(len(r)/=4.or.r(1)/='tail')error stop 2"//nl// &
  "a=[character(len=0)::'','','']"//nl//'call probe(a)'//nl// &
  'r=pack(a,.false.)'//nl//'if(size(r)/=0.or.len(r)/=0)error stop 3'//nl// &
  'contains'//nl//'subroutine probe(x)'//nl//'character(len=*),intent(in)::x(:)'//nl// &
  'call inspect(pack(x,[.true.,.false.,.true.]),len(x))'//nl//'end subroutine'//nl// &
  'subroutine inspect(y,n)'//nl//'character(len=*),intent(in)::y(:)'//nl// &
  'integer,intent(in)::n'//nl//'if(len(y)/=n.or.size(y)/=2)error stop 4'//nl//'end subroutine'
 call compile_body(body);call run(.true.,'assumed/deferred actual, reallocation and zero LEN');healthy=p
 body='character(len=2),allocatable::a(:),v(:)'//nl// &
  'if(len(pack(a,.false.,v))/=2)error stop 1'//nl//'if(kind(pack(a,.false.,v))/=1)error stop 2'
 call compile_body(body);call run(.true.,'unallocated fixed-LEN metadata needs no values')
 body='character(len=2)::a(3)'//nl//'character(len=:),allocatable::r(:)'//nl// &
  'r=pack(a,.false.)'//nl//'if(size(r)/=0.or.len(r)/=2)error stop 1'
 call compile_body(body);call run(.true.,'false MASK skips undefined selected payload')
 do k=1,3
  body='character(len=:),allocatable::a(:),v(:)'//nl// &
   "a=[character(len=2)::'']"//nl//"v=[character(len=3)::'']"//nl
  if(k==1)body=body//'print *,pack(a,.false.,v)'
  if(k==2)body=body//'print *,len(pack(a,.false.,v))'
  if(k==3)body=body//'print *,pack(a,.true.,v)'
  call compile_body(body);call run(.false.,'VECTOR runtime LEN mismatch rejects even no selected/tail values')
 enddo
 body='character(len=:),allocatable::a(:),v(:)'//nl// &
  'allocate(character(len=2)::a(0))'//nl//'allocate(character(len=3)::v(0))'//nl// &
  'print *,len(pack(a,.false.,v))'
 call compile_body(body);call run(.false.,'empty ARRAY/VECTOR LEN mismatch')
 source='module m'//nl//'integer::calls=0'//nl//'contains'//nl// &
  'impure elemental logical function choose(i)'//nl//'integer,intent(in)::i'//nl// &
  'calls=calls+1'//nl//'choose=i/=2'//nl//'end function'//nl//'end module'//nl// &
  'program p'//nl//'use m'//nl//'implicit none'//nl// &
  'character(len=:),allocatable::a(:),r(:)'//nl//"a=['aa','bb','cc']"//nl// &
  'if(len(pack(a,choose([1,2,3])))/=2)error stop 1'//nl// &
  'if(calls/=0)error stop 2'//nl//'r=pack(a,choose([1,2,3]))'//nl// &
  'if(calls/=3.or.size(r)/=2)error stop 3'//nl// &
  "if(r(1)/='aa'.or.r(2)/='cc')error stop 4"//nl//'end program'
 call compile_source();call run(.true.,'LEN ignores impure MASK; materialized MASK runs once')
 body='character(len=:),allocatable::a(:),r(:)'//nl// &
  'allocate(character(len=65536)::a(129))'//nl//"a='x'"//nl// &
  'r=pack(pack(a,.true.),.true.)'
 call compile_body(body);call run(.false.,'nested PACK retained CHARACTER cache exceeds shared byte cap')
 body='character(len=:),allocatable::a(:),r(:)'//nl// &
  'allocate(character(len=65536)::a(128))'//nl//"a='x'"//nl// &
  'r=pack(pack(a,.true.),.true.)'//nl//'if(len(r)/=65536.or.size(r)/=128)error stop 1'
 call compile_body(body);call run(.true.,'nested PACK exact shared byte cap')
 body='character(len=:),allocatable::a(:),v(:)'//nl// &
  "a=['aa','bb']"//nl//"v=['zz','yy']"//nl//'print *,len(pack(a,.true.,v))'
 call compile_body(body);root=0
 do j=1,p%ne
  if(p%expressions(j)%kind==ex_call.and.p%expressions(j)%op=='pack')root=j
 enddo
 call expect(root>0,'PACK root located')
 a=p%expressions(root)%args(1);v=p%expressions(root)%args(3)
 do k=1,9
  bad=p
  select case(k)
  case(1);bad%expressions(root)%character_len=2
  case(2);bad%expressions(a)%character_len=2
  case(3);bad%expressions(v)%real_kind=8
  case(4);bad%expressions(root)%args(1)=root
  case(5);bad%expressions(root)%rank=2
  case(6);bad%expressions(root)%dims(1)=1
  case(7);bad%expressions(root)%args(3)=p%ne+1
  case(8)
   deallocate(bad%expressions(root)%args)
   allocate(bad%expressions(root)%args(0:2))
   bad%expressions(root)%args(:)=p%expressions(root)%args
  case(9);bad%expressions(root)%constructor_owner=1
  end select
  call expect(.not.valid_pack_header(bad,root),'PACK metadata-only header rejects forged cache/schema')
  d=diagnostic_t();call execute_program(bad,d,max_steps=1000000_int64)
  call expect(d%code/=0,'LEN cannot hide invalid PACK metadata')
 enddo
 p=healthy;call run(.true.,'healthy retry after mismatch, byte cap and malformed metadata')
 print *,'Runtime-length CHARACTER PACK native checks:',checks
contains
 subroutine compile_body(text)
  character(*),intent(in)::text
  source='program p'//nl//'implicit none'//nl//text//nl//'end program'
  call compile_source()
 end subroutine
 subroutine compile_source()
  d=diagnostic_t();call parse_subset(source,p,d);call expect(d%code==0,'parse PACK fixture')
  d=diagnostic_t();call verify_frontend(source,p,d);call expect(d%code==0,'verify PACK fixture')
 end subroutine
 subroutine run(ok,label)
  logical,intent(in)::ok
  character(*),intent(in)::label
  d=diagnostic_t();call execute_program(p,d,max_steps=1000000_int64)
  call expect((d%code==0).eqv.ok,label)
 end subroutine
 subroutine expect(ok,label)
  logical,intent(in)::ok
  character(*),intent(in)::label
  checks=checks+1
  if(ok)return
  print *,label,' case=',k
  if(allocated(d%message))print *,d%message
  error stop 1
 end subroutine
end program
