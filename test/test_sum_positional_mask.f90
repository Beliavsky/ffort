program test_sum_positional_mask
 use iso_fortran_env, only: int64
 use fi_ir
 use fi_parser, only: parse_subset
 use fi_frontend, only: verify_frontend
 use fi_runtime, only: execute_program
 implicit none
 type(program_t) :: p
 type(diagnostic_t) :: d
 character(*), parameter :: nl=new_line('a')
 character(:), allocatable :: src, shape
 integer :: rank, j, k, roots(2), tmp, checks
 checks=0
 do rank=1,3
 select case(rank)
 case(1);shape='2'
 case(2);shape='2,3'
 case(3);shape='2,3,4'
 end select
 src='program p'//nl//'integer::a('//shape//')'//nl//'a=2'//nl// &
 'print *,sum(a,.true.),sum(a,.false.),sum(a,a>1)'//nl//'end program'
 call run_ok(src)
 src='program p'//nl//'integer::a('//shape//')'//nl//'a=2'//nl// &
 'print *,sum(a,.true.),sum(a,.true.)'//nl//'end program'
 call run_ok(src)
 if(rank==3)then
 roots=0;k=0
 do j=1,p%ne
 if(p%expressions(j)%kind==ex_call.and.p%expressions(j)%op=='sum')then
 k=k+1;roots(k)=j
 endif
 enddo
 call expect(k==2,'two SUM occurrence roots')
 tmp=p%expressions(roots(1))%args(2)
 p%expressions(roots(1))%args(2)=p%expressions(roots(2))%args(2)
 p%expressions(roots(2))%args(2)=tmp
 call verify_frontend(src,p,d)
 call expect(d%code/=0,'same-valued MASK occurrence swap rejected')
 endif
 enddo
 src='program p'//nl//'real(8)::a(2,3,4)'//nl//'a=0.5_8'//nl// &
 'call take(sum(a,.true.))'//nl//'contains'//nl//'subroutine take(x)'//nl// &
 'real(8),intent(in)::x'//nl//'print *,x'//nl//'end subroutine'//nl//'end program'
 call run_ok(src)
 print *,'SUM positional MASK checks:',checks
contains
 subroutine run_ok(s)
 character(*),intent(in)::s
 call parse_subset(s,p,d);call expect(d%code==0,'parse')
 call verify_frontend(s,p,d);call expect(d%code==0,'frontend')
 call execute_program(p,d,max_steps=100000_int64);call expect(d%code==0,'runtime')
 end subroutine
 subroutine expect(ok,label)
 logical,intent(in)::ok
 character(*),intent(in)::label
 checks=checks+1
 if(.not.ok)then
 print *,label
 if(allocated(d%message))print *,d%message
 error stop 1
 endif
 end subroutine
end program
