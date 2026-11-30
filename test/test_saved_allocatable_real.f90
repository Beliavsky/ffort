! SPDX-License-Identifier: MIT
program test_saved_allocatable_real
    use fi_ir
    use fi_parser, only: parse_subset
    use fi_frontend, only: verify_frontend
    use fi_runtime, only: execute_program
    implicit none
    character(*), parameter :: nl = new_line('a')
    character(*), parameter :: source = 'module caches'//nl// &
        'implicit none'//nl//'contains'//nl//'subroutine collect(n,x)'//nl// &
        'integer,intent(in)::n'//nl//'real,intent(out)::x'//nl// &
        'real,allocatable,save::cache(:)'//nl// &
        'if(allocated(cache))then'//nl//'x=sum(cache)'//nl// &
        'else'//nl//'x=-1.0'//nl//'end if'//nl//'cache=spread(3.0,1,n)'//nl// &
        'end subroutine'//nl//'end module'//nl//'program p'//nl// &
        'use caches'//nl//'implicit none'//nl//'real::x'//nl// &
        'call collect(3,x)'//nl//'if(x/=-1.0)error stop 1'//nl// &
        'call collect(2,x)'//nl//'if(x/=9.0)error stop 2'//nl// &
        'call collect(0,x)'//nl//'if(x/=6.0)error stop 3'//nl// &
        'call collect(1,x)'//nl//'if(x/=0.0)error stop 4'//nl//'end program'
    type(program_t) :: p
    type(diagnostic_t) :: d
    integer :: i, s, trial
    call parse_subset(source,p,d)
    if(d%code/=0)then
        print *,d%message
        error stop 5
    end if
    call verify_frontend(source,p,d)
    if(d%code/=0)then
        print *,d%message
        error stop 6
    end if
    do trial=1,2
        call execute_program(p,d)
        if(d%code/=0)then
            print *,d%message
            error stop 7
        end if
    end do
    s=0
    do i=1,p%ns
        if(p%symbols(i)%name=='cache')s=i
    end do
    if(s==0)error stop 8
    p%symbols(s)%is_target=.true.
    call verify_frontend(source,p,d)
    if(d%code==0)error stop 9
    d=diagnostic_t()
    call execute_program(p,d)
    if(d%code/=2)error stop 10
    print '(a)','PASS: saved allocatable assignment growth/shrink, clean executions, and TARGET guards'
end program
