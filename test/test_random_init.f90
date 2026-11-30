program test_random_init
use,intrinsic::iso_fortran_env,only:int64
use fi_ir
use fi_parser,only:parse_subset
use fi_frontend,only:verify_frontend
use fi_runtime
implicit none
type(program_t)::p,q,bad
type(diagnostic_t)::d
type(scalar_session_t)::session
type(value_t)::v
integer(int64)::state,expected
integer::checks=0,i,j,k,pc,root,other,frontier,sym,init,n
character(20)::num,prev
logical::defined
character(:),allocatable::src,body
character(*),parameter::nl=new_line('a'),simple='program p'//nl//'call random_init(.true.,.true.)'//nl//'end program'
call compile(simple)
state=17;call execute_program(p,d,random_state=state)
call check(d%code==0.and.state==104729,'repeatable reset')
call compile('program p'//nl//'call random_init(image_distinct=.false.,repeatable=.true.)'//nl//'end program')
state=19;call execute_program(p,d,random_state=state)
call check(d%code==0.and.state==104729,'reordered false image same seed')
call compile('program p'//nl//'call random_init(.false.,.true.)'//nl//'end program')
state=17;call execute_program(p,d,random_state=state)
call check(d%code==2.and.state==17,'false repeatable atomic')
call compile('program p'//nl//'logical::z'//nl//'call random_init(.true.,z)'//nl//'end program')
state=17;call execute_program(p,d,random_state=state)
call check(d%code==2.and.state==17,'undefined second atomic')
! The first control may consume shared RNG. Failure in either validation or
! subsequent evaluation restores this stream, not unrelated allowed effects.
do i=1,2
 body='call random_init(touch(),.true.)'
 if(i==2)body='call random_init(touch(),z)'
 src='program p'//nl//'logical::z'//nl//body//nl//'contains'//nl// &
 'logical function touch() result(r)'//nl//'real::x'//nl// &
 'call random_number(x)'//nl//'r=.false.'//nl//'end function'//nl//'end program'
 call compile(src);state=17
 call execute_program(p,d,random_state=state)
 call check(d%code==2.and.state==17,'control function RNG failure rollback')
enddo
call compile('program p'//nl//'real::a(3),b(3)'//nl//'call reset()'//nl//'call random_number(a)'//nl// &
 'call random_init(.true.,.false.)'//nl//'call random_number(b)'//nl//'if(any(a/=b))error stop 1'//nl// &
 'contains'//nl//'subroutine reset()'//nl//'call random_init(.true.,.true.)'//nl//'end subroutine'//nl//'end program')
state=17;call execute_program(p,d,random_state=state)
call check(d%code==0,'nested shared stream reset')
! Unused instruction fields and logical root caches are canonical in both paths.
do k=1,2
 do i=1,31
  call parse_subset(simple,p,d);call check(d%code==0,'mutation baseline')
  pc=0
  do j=1,p%nc
   if(p%code(j)%op==op_random_init)pc=j
  enddo
  root=p%code(pc)%a
  select case(i)
  case(1);p%code(pc)%symbol=1
  case(2);p%code(pc)%a=0
  case(3);p%code(pc)%b=p%ne+1
  case(4);p%code(pc)%c=1
  case(5);p%code(pc)%d=1
  case(6);p%code(pc)%target=1
  case(7);p%code(pc)%component=1
  case(8);p%code(pc)%generic_id=1
  case(9);p%code(pc)%third=1
  case(10);p%code(pc)%bound_type=1
  case(11);p%code(pc)%bound_binding=1
  case(12);allocate(p%code(pc)%items(0))
  case(13);p%code(pc)%format=''
  case(14);p%code(pc)%construct_name='bad'
  case(15);p%code(pc)%scope=1
  case(16);p%code(pc)%format_expr=root
  case(17);p%code(pc)%advance_expr=root
  case(18);p%code(pc)%advance_mode=1
  case(19);p%expressions(root)%typ=ty_integer
  case(20);p%expressions(root)%real_kind=8
  case(21);p%expressions(root)%rank=1
  case(22);p%expressions(root)%extent=1
  case(23);p%expressions(root)%dims(1)=1
  case(24);p%expressions(root)%left=root
  case(25);p%expressions(root)%value%i=1
  case(26);p%expressions(root)%value%r=1
  case(27);p%expressions(root)%value%s='x'
  case(28);allocate(p%expressions(root)%value%record)
  case(29);p%expressions(root)%character_len=1
  case(30);allocate(p%expressions(root)%args(0:0));p%expressions(root)%args=root
  case(31);p%expressions(root)%scope=1
  end select
  state=17
  if(k==1)then
   call verify_frontend(simple,p,d)
  else
   call execute_program(p,d,random_state=state)
  endif
  call check(d%code/=0.and.state==17,'malformed before RNG change')
 enddo
enddo
! Same-valued actual occurrence swaps must not pass either association spelling.
do i=1,2
 src=simple
 if(i==2)src='program p'//nl//'call random_init(image_distinct=.true.,repeatable=.true.)'//nl//'end program'
 call parse_subset(src,p,d);call check(d%code==0,'swap parse')
 do j=1,p%nc
  if(p%code(j)%op==op_random_init)pc=j
 enddo
 root=p%code(pc)%a;p%code(pc)%a=p%code(pc)%b;p%code(pc)%b=root
 call verify_frontend(src,p,d);call check(d%code/=0,'same-valued source swap')
enddo
call parse_subset('program p'//nl//'contains'//nl//'pure subroutine reset()'//nl// &
 'call inner()'//nl//'end subroutine'//nl//'subroutine inner()'//nl// &
 'call random_init(.true.,.true.)'//nl//'end subroutine'//nl//'end program',p,d)
call check(d%code/=0,'pure transitive reset rejected')
! Existing retained session frontier: reset once, then append draws without replay.
body='program p'//nl//'real::x,y'//nl//'call random_init(.true.,.false.)'//nl//'call random_number(x)'//nl
call compile(body//'end program')
call execute_scalar_session(session,p,d);call check(d%code==0,'retained reset first suffix')
call inspect_scalar_session(session,1,v,defined,d);call check(d%code==0.and.defined,'first retained draw')
expected=mod(16807_int64*104729_int64,2147483647_int64)
call check(abs(v%r-real(expected)/2147483647.0)<1.0e-6,'first retained PRNG value')
frontier=scalar_session_frontier(session)
call compile(body//'call random_number(y)'//nl//'end program')
call execute_scalar_session(session,p,d);call check(d%code==0,'retained second suffix')
call inspect_scalar_session(session,2,v,defined,d);call check(d%code==0.and.defined,'second retained draw')
expected=mod(16807_int64*expected,2147483647_int64)
call check(abs(v%r-real(expected)/2147483647.0)<1.0e-6,'second retained PRNG value no replay')
call execute_scalar_session(session,p,d);call check(d%code==0,'unchanged retained program no replay')
call check(scalar_session_frontier(session)>frontier,'frontier advanced')
! A nested reset in a control is also part of the RNG-only rollback.
src='program p'//nl//'call random_init(touch(),.true.)'//nl//'contains'//nl// &
 'logical function touch() result(r)'//nl//'call random_init(.true.,.false.)'//nl// &
 'r=.false.'//nl//'end function'//nl//'end program'
call compile(src);state=17
call execute_program(p,d,random_state=state)
call check(d%code==2.and.state==17,'nested reset control rollback')
call compile(simple);state=17
call execute_program(p,d,random_state=state)
call check(d%code==0.and.state==104729,'healthy execution after failed control')
call compile('program p'//nl//'integer::k'//nl//'k=kind(touch())'//nl// &
 'if(k/=4)error stop 1'//nl//'contains'//nl//'logical function touch() result(r)'//nl// &
 'call random_init(.true.,.true.)'//nl//'r=.true.'//nl//'end function'//nl//'end program')
state=17;call execute_program(p,d,random_state=state)
call check(d%code==0.and.state==17,'KIND metadata never executes reset body')
call parse_subset('program p'//nl//'contains'//nl//'simple subroutine reset()'//nl// &
 'call inner()'//nl//'end subroutine'//nl//'subroutine inner()'//nl// &
 'call random_init(.true.,.true.)'//nl//'end subroutine'//nl//'end program',p,d)
call check(d%code/=0,'simple transitive reset rejected')
src='program p'//nl//'call random_init( & '//nl//' .true., & '//nl//' .true.)'//nl//'end program'
call parse_subset(src,p,d);call check(d%code==0,'ambiguous continued controls parse')
call verify_frontend(src,p,d);call check(d%code/=0,'equal-column continued controls fail closed')
! Bounded constant dependency proof checks initializer identity and caches.
do i=1,10
 src='program p'//nl//'logical,parameter::a=.true.,r=a'//nl//'call random_init(r,.true.)'//nl//'end program'
 call compile(src)
 do j=1,p%ns
  if(p%symbols(j)%name=='r')sym=j
 enddo
 init=p%symbols(sym)%initializer_expr
 select case(i)
 case(1);p%symbols(sym)%constant_value%l=.false.
 case(2);p%symbols(sym)%constant_value%i=1
 case(3);p%symbols(sym)%constant_value%r=1
 case(4);p%symbols(sym)%constant_value%s='x'
 case(5);allocate(p%symbols(sym)%constant_values(0))
 case(6);p%expressions(init)%scope=p%np+1
 case(7);p%symbols(sym)%initializer_expr=p%ne+1
 case(8);p%symbols(sym)%parameter_ready=.false.
 case(9);p%symbols(sym)%scope=p%np+1
 case(10);p%symbols(sym)%initializer_expr=p%code(1)%a
 end select
 state=17;call execute_program(p,d,random_state=state)
 call check(d%code/=0.and.state==17,'parameter proof failure preserves RNG')
enddo
call compile('program p'//nl//'logical,parameter::r=abs(-2)==2'//nl// &
 'call random_init(r,.true.)'//nl//'end program')
state=17;call execute_program(p,d,random_state=state)
call check(d%code==0.and.state==104729,'scalar intrinsic parameter supported')
call compile('program p'//nl//'logical,parameter::a(1)=[.true.]'//nl// &
 'call random_init(all(a),.true.)'//nl//'end program')
state=17;call execute_program(p,d,random_state=state)
call check(d%code/=0.and.state==17,'array parameter initializer bounded exclusion')
call compile('program p'//nl//'logical::a(1)'//nl//'a=.true.'//nl// &
 'call random_init(all(a),.true.)'//nl//'end program')
state=17;call execute_program(p,d,random_state=state)
call check(d%code==0.and.state==104729,'ordinary array reduction control unchanged')
do n=15,16
 src='program p'//nl//'logical,parameter::p1=.true.'//nl
 do j=2,n
  write(num,'(i0)')j;write(prev,'(i0)')j-1
  src=src//'logical,parameter::p'//trim(num)//'=p'//trim(prev)//nl
 enddo
 write(num,'(i0)')n
 src=src//'call random_init(p'//trim(num)//',.true.)'//nl//'end program'
 call compile(src);state=17
 call execute_program(p,d,random_state=state)
 if(n==15)then
  call check(d%code==0.and.state==104729,'parameter depth16 allowed')
 else
  call check(d%code/=0.and.state==17,'parameter depth17 excluded')
 endif
enddo
do n=6,7
 src='program p'//nl//'logical,parameter::p1=.true.'//nl
 do j=2,n
  write(num,'(i0)')j;write(prev,'(i0)')j-1
  src=src//'logical,parameter::p'//trim(num)//'=p'//trim(prev)//'.and.p'//trim(prev)//nl
 enddo
 write(num,'(i0)')n
 src=src//'call random_init(p'//trim(num)//',.true.)'//nl//'end program'
 call compile(src);state=17
 call execute_program(p,d,random_state=state)
 if(n==6)then
  call check(d%code==0.and.state==104729,'parameter expanded126 allowed')
 else
  call check(d%code/=0.and.state==17,'parameter expanded254 excluded')
 endif
enddo
call compile(simple);state=17
call execute_program(p,d,random_state=state)
call check(d%code==0.and.state==104729,'proof failure modes do not leak')
print *,'RANDOM_INIT native checks:',checks
contains
subroutine compile(text)
 character(*),intent(in)::text
 call parse_subset(text,p,d);call check(d%code==0,'parse')
 call verify_frontend(text,p,d);call check(d%code==0,'adapter')
end subroutine
subroutine check(ok,label)
 logical,intent(in)::ok
 character(*),intent(in)::label
 checks=checks+1
 if(.not.ok)then
  print *,label,'case',i,k
  if(allocated(d%message))print *,d%message
  error stop 1
 endif
end subroutine
end program
