! SPDX-License-Identifier: MIT
program test_internal_substring_read_runtime
 use,intrinsic::iso_fortran_env,only:int64
 use fi_ir
 use fi_parser,only:parse_subset
 use fi_frontend,only:verify_frontend
 use fi_runtime,only:execute_program
 implicit none
 character(*),parameter::nl=new_line('a')
 type(program_t)::p,q,base
 type(diagnostic_t)::d
 type(block_t),allocatable::shifted_blocks(:)
 character(:),allocatable::source
 integer::checks=0,pc,j,k,root,s,lo,hi,stat_symbol,target,previous,newroot
 source='program p'//nl//'character(12)::text'//nl//'integer::i,j,n,st'//nl//'real::r'//nl// &
 "text='xx12 3.5zz';i=3;j=8"//nl//'read(text(i+0:j),*,iostat=st)n,r'//nl// &
 'if(st/=0.or.n/=12.or.abs(r-3.5)>0.001)error stop 1'//nl// &
 "if(text/='xx12 3.5zz')error stop 2"//nl//'end program'
 call compile(source);base=p;pc=0
 do j=1,p%nc
  if(p%code(j)%op==op_read_internal)pc=j
 enddo
 call check(pc>0,'internal READ found')
 root=p%code(pc)%a;s=p%expressions(root)%symbol;lo=p%expressions(root)%left;hi=p%expressions(root)%right
 stat_symbol=p%expressions(p%code(pc)%b)%symbol;target=p%expressions(p%code(pc)%items(1))%symbol
 call execute_program(p,d);call check(d%code==0,'mixed conversion and file unchanged')
 do k=1,39
  q=base
  select case(k)
  case(1);q%expressions(root)%symbol=0
  case(2);q%expressions(root)%third=lo
  case(3);q%expressions(root)%stride=1
  case(4);q%expressions(root)%rank=1
  case(5);q%expressions(root)%extent=1
  case(6);q%expressions(root)%dims(1)=1
  case(7);q%expressions(root)%character_len=12
  case(8);q%expressions(root)%typ=ty_integer
  case(9);q%expressions(root)%real_kind=8
  case(10);q%expressions(root)%left=root
  case(11);q%expressions(lo)%left=lo
  case(12);q%expressions(root)%right=q%ne+1
  case(13);q%expressions(root)%value%s='forged'
  case(14);q%expressions(root)%args=[lo]
  case(15);q%expressions(root)%parenthesized=.true.
  case(16);q%expressions(root)%lexical_block=1
  case(17);q%expressions(root)%scope=-1
  case(18);q%expressions(root)%generic_id=1
  case(19);q%expressions(root)%constructor_owner=1
  case(20);q%expressions(root)%length_expr=lo
  case(21);q%expressions(root)%triplet(1)=.false.
  case(22);q%symbols(s)%is_pointer=.true.
  case(23);q%symbols(s)%is_allocatable=.true.
  case(24);q%symbols(s)%is_optional=.true.
  case(25);q%symbols(s)%is_parameter=.true.
  case(26);q%symbols(s)%scope=-1
  case(27);q%symbols(s)%character_len=13
  case(28);q%expressions(hi)%symbol=stat_symbol
  case(29);q%expressions(hi)%symbol=target
  case(30);q%expressions(hi)%scope=-1
  case(31);q%expressions(lo)%kind=ex_user_call
  case(32);q%expressions(lo)%op='//'
  case(33);q%expressions(hi)%real_kind=8
  case(34);q%code(pc)%format='(a)'
  case(39);q%nb=max_blocks+1
  case(35:38)
   j=-1
   if(k==36)j=q%nb+1
   if(k>=37)then
    j=1;q%nb=1
    if(k==37)then
     q%blocks(1)%scope=1
    else
     allocate(shifted_blocks(0:0));shifted_blocks(0)=block_t()
     call move_alloc(shifted_blocks,q%blocks)
    endif
   endif
   q%code(pc)%lexical_block=j;q%expressions(root)%lexical_block=j
   q%expressions(lo)%lexical_block=j;q%expressions(hi)%lexical_block=j
   q%expressions(q%expressions(lo)%left)%lexical_block=j
   q%expressions(q%expressions(lo)%right)%lexical_block=j

  endselect
  call check(.not.valid_internal_read(q,q%code(pc)),'malformed substring READ proof')
  d=diagnostic_t();call verify_frontend(source,q,d)
  call check(d%code/=0,'malformed substring source binding')
  d=diagnostic_t();call execute_program(q,d)
  call check(d%code/=0,'malformed substring runtime denied')
 enddo
 call run_body("character(6)::t"//nl//'integer::x,st'//nl// &
 "t='xx42zz'"//nl//'read(t(3:4),*,iostat=st)x'//nl//'if(st/=0.or.x/=42)error stop 1')
 call run_body('character(8)::t'//nl//'integer::x(2),st'//nl// &
 "t=' 2*7 '"//nl//'read(t(:),*,iostat=st)x'//nl//'if(st/=0.or.any(x/=7))error stop 1')
 call run_body('character(8)::t'//nl//'integer::x(2),st'//nl// &
 "t=' ,9/';x=[3,4]"//nl//'read(t(:5),*,iostat=st)x'//nl// &
 'if(st/=0.or.any(x/=[3,9]))error stop 1')
 call run_body('character(8)::t'//nl//'integer::x,st'//nl// &
 "t='xx 5'"//nl//'read(t(3:),*,iostat=st)x'//nl//'if(st/=0.or.x/=5)error stop 1')
 call run_body('character(8)::t'//nl//'character(3)::x'//nl//'integer::st'//nl// &
 't="  ''abc'' "'//nl//'read(t(:),*,iostat=st)x'//nl//"if(st/=0.or.x/='abc')error stop 1")
 call run_body('character(1)::t'//nl//'integer::x,st'//nl// &
 "t='z'"//nl//'read(t(huge(1_8):-huge(1_8)),*,iostat=st)x'//nl// &
 'if(st>=0)error stop 1',.true.)
 ! Intrinsics in bounds deliberately excluded: use local INTEGER8 variables.
 call run_body('character(1)::t'//nl//'integer::x,st'//nl//'integer(8)::a,b'//nl// &
 "t='z';a=huge(1_8);b=-huge(1_8)"//nl//'read(t(a:b),*,iostat=st)x'//nl//'if(st>=0)error stop 1')
 call run_body('character(1)::t'//nl//'integer::x,st'//nl// &
 'read(t(2:1),*,iostat=st)x'//nl//'if(st>=0)error stop 1')
 call run_body('character(3)::t'//nl//'integer::x,st'//nl// &
 "t='abc'"//nl//'read(t(:),*,iostat=st)x'//nl//'if(st<=0)error stop 1')
 call run_body('character(3)::t'//nl//'integer::x,st'//nl// &
 "t='123'"//nl//'read(t(0:2),*,iostat=st)x',runtime_bad=.true.)
 call run_body('character(3)::t'//nl//'integer::x,st'//nl// &
 'read(t(1:2),*,iostat=st)x',runtime_bad=.true.)
 call run_body('character(4)::t'//nl//'integer,parameter::a=2**1,b=2**2'//nl//'integer::x,st'//nl// &
 "t='x123'"//nl//'read(t(a:b),*,iostat=st)x'//nl//'if(st/=0.or.x/=123)error stop 1')
 do j=1,p%nc
  if(p%code(j)%op==op_read_internal)pc=j
 enddo
 q=p
 do j=1,q%ns
  if(trim(q%symbols(j)%name)=='a')q%symbols(j)%constant_value%i=3_int64
 enddo
 call check(.not.valid_internal_read(q,q%code(pc)),'parameter bound cache revalidated')
 d=diagnostic_t();call execute_program(q,d)
 call check(d%code/=0,'forged parameter bound cache runtime denial')
 q=base;pc=0
 do j=1,q%nc
  if(q%code(j)%op==op_read_internal)pc=j
 enddo
 root=q%code(pc)%a;previous=q%expressions(root)%left
 do j=1,28
  q%ne=q%ne+1;q%expressions(q%ne)=q%expressions(previous)
  q%expressions(q%ne)%kind=ex_binary;q%expressions(q%ne)%symbol=0;q%expressions(q%ne)%op='+'
  q%expressions(q%ne)%left=previous;q%expressions(q%ne)%right=previous
  previous=q%ne
 enddo
 q%ne=q%ne+1;newroot=q%ne;q%expressions(newroot)=q%expressions(root)
 q%expressions(newroot)%left=previous;q%code(pc)%a=newroot
 call check(valid_internal_read(q,q%code(pc)),'bounded shared DAG admitted')
 d=diagnostic_t();call execute_program(q,d,max_steps=100_int64)
 call check(d%code/=0,'shared DAG runtime work budget')
 call compile('program p'//nl//'integer::x'//nl//"call take('xx42',x)"//nl// &
 'if(x/=42)error stop 1'//nl//'contains'//nl//'subroutine take(t,x)'//nl// &
 'character(*),intent(in)::t'//nl//'integer,intent(out)::x'//nl//'integer::st'//nl// &
 'read(t(3:),*,iostat=st)x'//nl//'end subroutine'//nl//'end program')
 call execute_program(p,d);call check(d%code==0,'assumed-length internal READ')
 source='program p'//nl//'contains'//nl//'pure subroutine take(t,x)'//nl// &
 'character(*),intent(in)::t'//nl//'integer,intent(out)::x'//nl//'integer::st'//nl// &
 'read(t(3:),*,iostat=st)x'//nl//'end subroutine'//nl//'end program'
 d=diagnostic_t();call parse_subset(source,p,d)
 call check(d%code==0,'PURE internal READ parser retains prior policy')
 call verify_frontend(source,p,d)
 call check(d%code/=0.and.index(d%message,'READ statement is not allowed in a PURE procedure')>0, &
 'PURE internal READ producer boundary unchanged')
 print *,'PASS: internal substring READ runtime checks:',checks
contains
 subroutine run_body(body,parse_bad,runtime_bad)
  character(*),intent(in)::body
  logical,optional,intent(in)::parse_bad,runtime_bad
  d=diagnostic_t();call parse_subset('program p'//nl//body//nl//'end program',p,d)
  if(present(parse_bad))then
   if(parse_bad)then
    call check(d%code/=0,'unsupported bound expression rejected');return
   endif
  endif
  if(d%code/=0)print *,d%message
  call check(d%code==0,'case parses')
  call verify_frontend('program p'//nl//body//nl//'end program',p,d)
  call check(d%code==0,'case source binding')
  call execute_program(p,d)
  if(present(runtime_bad))then
   if(runtime_bad)then
    call check(d%code/=0,'invalid runtime substring rejected');return
   endif
  endif
  if(d%code/=0)print *,d%message
  call check(d%code==0,'case executes')
 end subroutine
 subroutine compile(text)
  character(*),intent(in)::text
  d=diagnostic_t();call parse_subset(text,p,d)
  if(d%code/=0)print *,d%message
  call check(d%code==0,'parse')
  call verify_frontend(text,p,d)
  if(d%code/=0)print *,d%message
  call check(d%code==0,'frontend')
 end subroutine
 subroutine check(ok,label)
  logical,intent(in)::ok
  character(*),intent(in)::label
  checks=checks+1
  if(.not.ok)then
   print *,'FAIL ',checks,': ',label
   if(d%code/=0)print *,d%message
   error stop 1
  endif
 end subroutine
end program
