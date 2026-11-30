program test_mvbits
use,intrinsic::iso_fortran_env,only:int64
use fi_ir
use fi_parser,only:parse_subset
use fi_frontend,only:verify_frontend
use fi_runtime
implicit none
type(program_t)::p,q
type(diagnostic_t)::d
type(scalar_session_t)::session
type(value_t)::v
integer::checks=0,i,j,k,pc,roots(5),r,s,old,frontier
logical::defined
character(:),allocatable::src,base
character(*),parameter::nl=new_line('a')
base='program p'//nl//'integer(8)::f,t,fp,n,tp'//nl//'f=15_8'//nl//'t=0_8'//nl//'fp=0_8'//nl//'n=4_8'//nl//'tp=4_8'//nl// &
'call mvbits(f,fp,n,t,tp)'//nl//'if(t/=240_8)error stop 1'//nl//'end program'
call compile(base);call execute_program(p,d);call check(d%code==0,'baseline bits')
q=p;pc=0
do j=1,p%nc
 if(p%code(j)%op==op_mvbits)pc=j
enddo
call check(pc>0,'opcode')
do i=1,22
 p=q
 associate(ins=>p%code(pc))
 select case(i)
 case(1);ins%a=0
 case(2);ins%b=p%ne+1
 case(3);ins%c=-1
 case(4);ins%d=ins%a
 case(5);ins%third=0
 case(6);ins%symbol=0
 case(7);ins%target=1
 case(8);ins%component=1
 case(9);ins%generic_id=1
 case(10);ins%bound_type=1
 case(11);ins%bound_binding=1
 case(12);allocate(ins%items(0))
 case(13);ins%format='x'
 case(14);ins%format_expr=1
 case(15);ins%advance_expr=1
 case(16);ins%advance_mode=1
 case(17);ins%construct_name='x'
 case(18);ins%scope=1
 case(19);p%symbols(ins%symbol)%is_parameter=.true.
 case(20);p%symbols(ins%symbol)%dummy_intent=1
 case(21);p%expressions(ins%d)%parenthesized=.true.
 case(22);p%symbols(ins%symbol)%is_pointer=.true.
 endselect
 end associate
 call verify_frontend(base,p,d);call check(d%code/=0,'instruction adapter mutation')
 d=diagnostic_t();call execute_program(p,d);call check(d%code/=0,'instruction runtime mutation')
enddo
roots=[q%code(pc)%a,q%code(pc)%b,q%code(pc)%c,q%code(pc)%d,q%code(pc)%third]
do k=1,5
 do i=1,18
  p=q;r=roots(k)
  associate(e=>p%expressions(r))
  select case(i)
  case(1);e%typ=ty_real
  case(2);e%real_kind=2
  case(3);e%rank=1
  case(4);e%extent=1
  case(5);e%dims(1)=1
  case(6);e%character_len=0
  case(7);e%scope=1
  case(8);e%left=r
  case(9);e%right=p%ne+1
  case(10);allocate(e%args(0:0));e%args=1
  case(11);e%value%tag=ty_integer
  case(12);e%value%i=1
  case(13);e%value%r=1
  case(14);e%value%l=.true.
  case(15);e%value%real_kind=8
  case(16);e%value%s='x'
  case(17);allocate(e%value%record)
  case(18);e%symbol=p%ns+1
  endselect
  end associate
  call verify_frontend(base,p,d);call check(d%code/=0,'operand adapter mutation')
  d=diagnostic_t();call execute_program(p,d);call check(d%code/=0,'operand runtime mutation')
 enddo
enddo
! Every actual slot rejects an indirect malformed edge, even before value reads.
do k=1,5
 p=q;r=roots(k);old=roots(mod(k,5)+1)
 p%expressions(r)%left=old;p%expressions(old)%left=r
 call verify_frontend(base,p,d);call check(d%code/=0,'indirect actual cycle adapter')
 d=diagnostic_t();call execute_program(p,d);call check(d%code/=0,'indirect actual cycle runtime')
 p=q;s=p%expressions(r)%symbol;p%symbols(s)%rank=1
 call verify_frontend(base,p,d);call check(d%code/=0,'stale declaration shape adapter')
 d=diagnostic_t();call execute_program(p,d);call check(d%code/=0,'stale declaration shape runtime')
enddo
! Public container bounds are checked before indexing.
p=q
block
 type(expr_t),allocatable::shifted(:)
 allocate(shifted(0:p%ne-1));shifted=p%expressions(:p%ne)
 call move_alloc(shifted,p%expressions)
end block
call check(.not.valid_mvbits(p,p%code(pc)),'expression lower bound header')
d=diagnostic_t();call execute_program(p,d);call check(d%code/=0,'expression lower bound runtime')
p=q;p%ns=size(p%symbols)+1
call check(.not.valid_mvbits(p,p%code(pc)),'symbol count header')
p=q;p%np=size(p%procedures)+1
call check(.not.valid_mvbits(p,p%code(pc)),'procedure count header')
! Equal-valued source occurrences may not be substituted, including keywords.
do i=1,2
 src='program p'//nl//'integer::f,t,x,y,z'//nl//'f=1'//nl//'t=1'//nl//'x=1'//nl//'y=1'//nl//'z=1'//nl
 if(i==1)src=src//'call mvbits(f,x,y,t,z)'//nl//'end program'
 if(i==2)src=src//'call mvbits(topos=z,to=t,len=y,frompos=x,from=f)'//nl//'end program'
 call compile(src)
 do j=1,p%nc
  if(p%code(j)%op==op_mvbits)pc=j
 enddo
 old=p%code(pc)%b;p%code(pc)%b=p%code(pc)%c;p%code(pc)%c=old
 call verify_frontend(src,p,d);call check(d%code/=0,'same-valued positional keyword swap')
enddo
! Whole-variable alias uses the pre-call bit pattern.
call compile('program p'//nl//'integer(8)::a'//nl//'a=15_8'//nl//'call mvbits(a,0,4,a,4)'//nl//'if(a/=255_8)error stop 1'//nl//'end program')
call execute_program(p,d);call check(d%code==0,'FROM=TO snapshot')
! Retained append frontier: old transfer does not repeat after intervening assignment.
base='program p'//nl//'integer::a'//nl//'a=15'//nl//'call mvbits(a,0,4,a,4)'//nl
call compile(base//'end program');call execute_scalar_session(session,p,d)
call check(d%code==0,'session first')
call inspect_scalar_session(session,1,v,defined,d);call check(defined.and.v%i==255,'session first value')
call compile(base//'a=3'//nl//'end program');call execute_scalar_session(session,p,d)
call check(d%code==0,'session append')
call inspect_scalar_session(session,1,v,defined,d);call check(defined.and.v%i==3,'session no replay')
frontier=scalar_session_frontier(session);call execute_scalar_session(session,p,d)
call check(d%code==0.and.scalar_session_frontier(session)==frontier,'same session no replay')
print *,'MVBITS native checks:',checks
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
  print *,label,i,k
  if(allocated(d%message))print *,d%message
  error stop 1
 endif
end subroutine
end program
