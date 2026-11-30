program test_component_internal_write
 use,intrinsic::iso_fortran_env,only:int64
 use fi_ir
 use fi_parser,only:parse_subset
 use fi_frontend,only:verify_frontend
 use fi_runtime,only:execute_program
 implicit none
 type(program_t)::p
 type(diagnostic_t)::d
 character(*),parameter::nl=new_line('a')
 character(*),parameter::source='module model'//nl//'type :: rec'//nl// &
   'character(len=:),allocatable :: labels(:),other(:)'//nl//'end type'//nl//'end module'//nl// &
   'program main'//nl//'use model'//nl//'implicit none'//nl//'type(rec) :: row,copy'//nl// &
   'allocate(character(len=4)::row%labels(-1:1),row%other(-1:1),copy%labels(-1:1))'//nl// &
   "write(row%labels(-1),'(a)') 'ok'"//nl//'end program'//nl
 integer::mode,pc,e,s,f,q,i
 do mode=1,9
  call parse_subset(source,p,d)
  call expect(d%code==0,mode,'original parses')
  pc=0
  do i=1,p%nc
   if(p%code(i)%op==op_write_internal)pc=i
  end do
  call expect(pc>0,mode,'WRITE located')
  e=p%code(pc)%a;s=p%code(pc)%symbol;f=p%expressions(e)%left;q=p%expressions(e)%right
  select case(mode)
  case(2);p%expressions(e)%parenthesized=.true.
  case(3);p%expressions(e)%right=0
  case(4);p%expressions(e)%right=e
  case(5);p%symbols(s)%dummy_intent=1
  case(6);p%expressions(f)%rank=2
  case(7);p%expressions(q)%real_kind=8
  case(8);p%code(pc)%component=1
  case(9);p%expressions(f)%symbol=2 ! Real field, wrong source occurrence.
  end select
  call verify_frontend(source,p,d)
  call expect((d%code==0).eqv.(mode==1),mode,'adapter validates target metadata and source occurrence')
  if(mode==9)cycle
  d=diagnostic_t()
  call execute_program(p,d,max_steps=10000_int64)
  call expect(d%code==merge(0,2,mode==1),mode,'runtime independently validates target metadata')
 end do
 print *, 'PASS: internal WRITE component descriptors'
contains
 subroutine expect(ok,which,label)
  logical,intent(in)::ok
  integer,intent(in)::which
  character(*),intent(in)::label
  if(ok)return
  print *,which,label
  if(allocated(d%message))print *,d%message
  error stop 1
 end subroutine
end program
