program test_default_character
use,intrinsic::iso_fortran_env,only:int64
use fi_ir
use fi_parser,only:parse_subset
use fi_frontend,only:verify_frontend
use fi_runtime,only:execute_program,evaluate_constant
implicit none
type(program_t)::p
type(diagnostic_t)::d
type(value_t)::v
character(*),parameter::nl=new_line('a')
character(:),allocatable::src,expr,name
integer::fn,form,m,e,a,j,k,c,ks,checks
checks=0
 do fn=1,2
  name='ichar';if(fn==2)name='selected_char_kind'
  do form=1,3
   expr="ichar('A',8)";if(fn==2)expr="selected_char_kind('ASCII')"
   if(form==2)expr='kind('//expr//')'
   if(form==3.and.fn==1)expr='ichar(empty,8)'
   src='program p'//nl//'character::empty(0)'//nl//'print *,'//expr//nl//'end program'
   do m=0,28
    call parse_subset(src,p,d);call check(d%code==0,'baseline parse')
    e=0
    do j=1,p%ne
     if(p%expressions(j)%op==name)e=j
    end do
    call check(e>0,'found intrinsic');a=p%expressions(e)%args(1)
    select case(m)
    case(1);p%expressions(e)%typ=ty_real
    case(2);p%expressions(e)%real_kind=16
    case(3);p%expressions(e)%rank=3
    case(4);p%expressions(e)%extent=7
    case(5);p%expressions(e)%dims=3
    case(6);p%expressions(e)%value%i=1
    case(7);p%expressions(e)%value%real_kind=8
    case(8);p%expressions(e)%value%tag=ty_integer
    case(9);p%expressions(e)%value%r=1d0
    case(10);p%expressions(e)%value%l=.true.
    case(11);p%expressions(e)%value%s='hidden'
    case(12);allocate(p%expressions(e)%value%record)
    case(13);p%expressions(e)%left=a
    case(14);p%expressions(e)%right=a
    case(15);p%expressions(e)%length_expr=a
    case(16);p%expressions(e)%constructor_kind_expr=a
    case(17);p%expressions(e)%generic_id=1
    case(18);p%expressions(e)%intrinsic_mask=1
    case(19);p%expressions(e)%symbol=1
    case(20);p%expressions(e)%triplet(2)=.true.
    case(21);p%expressions(e)%args=[e]
    case(22);p%expressions(e)%args=[p%ne+1]
    case(23);p%expressions(e)%args=[0]
    case(24);deallocate(p%expressions(e)%args)
    case(25)
     deallocate(p%expressions(e)%args);allocate(p%expressions(e)%args(0:0));p%expressions(e)%args(0)=a
    case(26);p%expressions(a)%typ=ty_real
    case(27);p%expressions(a)%real_kind=8
    case(28);p%expressions(a)%rank=3
    end select
    call verify_frontend(src,p,d);call check((d%code==0).eqv.(m==0),'adapter mutation')
    d=diagnostic_t();call execute_program(p,d,max_steps=20000_int64)
    call check((d%code==0).eqv.(m==0),'runtime mutation')
   end do
  end do
 end do
 ! Independent LEN/KIND bindings and cache recomputation.
 src='program p'//nl//'integer,parameter::k=1'//nl//"character(len=2,kind=k)::c='AB'"//nl//'print *,len(c)'//nl//'end program'
 do m=0,6
  call parse_subset(src,p,d);call check(d%code==0,'declaration baseline')
  c=2;ks=1;k=p%symbols(c)%kind_expr
  select case(m)
  case(1);p%symbols(c)%kind_expr=p%symbols(c)%length_expr
  case(2);p%symbols(c)%kind_expr=0
  case(3);p%symbols(ks)%constant_value%i=2
  case(4);p%expressions(p%symbols(ks)%initializer_expr)%value%i=2
  case(5);p%symbols(ks)%initializer_expr=k
  case(6);p%symbols(c)%kind_expr=p%ne+1
  end select
  call verify_frontend(src,p,d);call check((d%code==0).eqv.(m==0),'declaration adapter')
  if(m==2)cycle ! Omitting explicit syntax is a source-identity violation, not invalid standalone IR.
  d=diagnostic_t();call execute_program(p,d,max_steps=20000_int64)
  call check((d%code==0).eqv.(m==0),'declaration runtime')
 end do
 ! CHARACTER PARAMETER name cache must agree with its initializer too.
 src='program p'//nl//"character(*),parameter::nm='ASCII'"//nl// &
 'integer,parameter::k=selected_char_kind(nm)'//nl//"character(kind=k)::c='A'"//nl//'print *,ichar(c)'//nl//'end program'
 do m=0,2
  call parse_subset(src,p,d);call check(d%code==0,'name parameter baseline')
  if(m==1)p%symbols(1)%constant_value%s='OTHER'
  if(m==2)p%expressions(p%symbols(1)%initializer_expr)%value%s='OTHER'
  call execute_program(p,d);call check((d%code==0).eqv.(m==0),'name cache recomputation')
 end do
 ! Same-valued selector roots still belong to distinct source occurrences.
 src='program p'//nl//"character(len=1,kind=1)::c='A'"//nl//'print *,ichar(c)'//nl//'end program'
 call parse_subset(src,p,d);call check(d%code==0,'same value roots baseline')
 k=p%symbols(1)%kind_expr;p%symbols(1)%kind_expr=p%symbols(1)%length_expr;p%symbols(1)%length_expr=k
 call verify_frontend(src,p,d);call check(d%code/=0,'same value root source identity')
 ! ICHAR KIND PARAMETER caches are checked independently of source verification.
 do m=0,2
  src='program p'//nl//'integer,parameter::k=8'//nl//"print *,ichar('A',k)"//nl//'end program'
  call parse_subset(src,p,d);call check(d%code==0,'ICHAR kind parameter baseline')
  if(m==1)p%symbols(1)%constant_value%i=4
  if(m==2)p%expressions(p%symbols(1)%initializer_expr)%value%i=4
  call execute_program(p,d);call check((d%code==0).eqv.(m==0),'ICHAR kind cache rejection')
 end do
 ! ASCII mapping is bounded even for forged bytes not producible by CHAR.
 call parse_subset('program p'//nl//"print *,ichar('A')"//nl//'end program',p,d)
 call check(d%code==0,'byte baseline');e=p%code(1)%items(1);a=p%expressions(e)%args(1)
 p%expressions(a)%value%s=achar(128)
 call evaluate_constant(p,e,v,d);call check(d%code/=0,'nonASCII byte rejected')
 ! Prelude error and successful prelude cannot leak the constant scope mode.
 src='program p'//nl//"character(kind=1)::c='A'"//nl//'print *,1'//nl//'end program'
 call parse_subset(src,p,d);call check(d%code==0,'prelude baseline')
 k=p%symbols(1)%kind_expr;p%expressions(k)%value%i=2
 call execute_program(p,d);call check(d%code/=0,'prelude error')
 p%expressions(k)%value%i=1;d=diagnostic_t()
 call execute_program(p,d);call check(d%code==0,'retry after prelude error')
 p%expressions(p%code(p%nc)%items(1))%scope=1;d=diagnostic_t()
 call execute_program(p,d);call check(d%code/=0,'scope guard restored after prelude')
 ! Ordinary executable expressions never acquire the constant-selector scope exemption.
 call parse_subset('program p'//nl//'print *,1'//nl//'end program',p,d)
 call check(d%code==0,'scope baseline');p%expressions(p%code(1)%items(1))%scope=1
 call execute_program(p,d);call check(d%code/=0,'ordinary out-of-frame rejected')
 print '(a,i0)','PASS default CHARACTER assertions: ',checks
contains
 subroutine check(ok,label)
 logical,intent(in)::ok
 character(*),intent(in)::label
 checks=checks+1
 if(ok)return
 print *,fn,form,m,label
 if(allocated(d%message))print *,d%message
 error stop 1
 end subroutine
end program
