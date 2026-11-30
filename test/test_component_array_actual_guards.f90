program test_component_array_actual_guards
 use,intrinsic::iso_fortran_env,only:int64
 use fi_ir
 use fi_parser,only:parse_subset
 use fi_frontend,only:verify_frontend
 use fi_runtime,only:execute_program
 implicit none
 type(program_t)::p
 type(diagnostic_t)::d
 character(*),parameter::nl=new_line('a')
 character(*),parameter::source='module model'//nl//'implicit none'//nl//'type :: rec'//nl// &
   'integer, allocatable :: matrix(:,:), other(:,:)'//nl//'end type'//nl//'contains'//nl// &
   'integer function count_cells(cells) result(n)'//nl//'integer,intent(in) :: cells(:,:)'//nl// &
   'n = size(cells)'//nl//'end function'//nl//'end module'//nl// &
   'program main'//nl//'use model'//nl//'implicit none'//nl//'type(rec) :: row'//nl//'integer :: n'//nl// &
   'allocate(row%matrix(-1:1,2:3))'//nl//'row%matrix = 5'//nl// &
   'n = count_cells(transpose(row%matrix))'//nl//'end program'//nl
 integer::mode,k,e,actual,field,dummy
 do mode=1,10
   call parse_subset(source,p,d)
   call expect(d%code==0,mode,'source parses')
   e=0
   do k=1,p%ne
     if(p%expressions(k)%kind==ex_user_call)e=k
   end do
   call expect(e>0,mode,'call found')
   dummy=p%procedures(p%expressions(e)%symbol)%args(1)
   actual=p%expressions(e)%args(1)
   field=p%expressions(actual)%args(1)
   select case(mode)
   case(2);p%symbols(dummy)%dummy_intent=3
   case(3);p%symbols(dummy)%is_allocatable=.true.
   case(4);p%symbols(dummy)%is_pointer=.true.
   case(5);p%expressions(field)%right=actual
   case(6);p%expressions(actual)%extent=6_int64
   case(7);p%expressions(actual)%args(1)=actual
   case(8);p%expressions(field)%symbol=2 ! Canonical but wrong source member.
   case(9);p%expressions(field)%left=field
   case(10);p%expressions(field)%scope=1
   end select
   call verify_frontend(source,p,d)
   call expect((d%code==0).eqv.(mode==1),mode,'frontend checks structure and source')
   if(mode==8)cycle
   d=diagnostic_t()
   call execute_program(p,d,max_steps=10000_int64)
   call expect(d%code==merge(0,2,mode==1),mode,'runtime enforces component call contract')
 end do
 print *, 'PASS: read-only component array actual guard variants',mode-1
contains
 subroutine expect(ok,trial,what)
   logical,intent(in)::ok
   integer,intent(in)::trial
   character(*),intent(in)::what
   if(ok)return
   print *,trial,what
   if(allocated(d%message))print *,d%message
   error stop 1
 end subroutine
end program
