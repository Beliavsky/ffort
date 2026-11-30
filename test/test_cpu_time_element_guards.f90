! SPDX-License-Identifier: MIT
program test_cpu_time_element_guards
    use fi_driver, only: compile_program
    use fi_frontend, only: verify_frontend
    use fi_ir, only: program_t, diagnostic_t, op_timing_query, valid_timing_query
    use fi_runtime, only: execute_program
    implicit none
    character(*),parameter :: nl = new_line('a')
    character(*),parameter :: source = &
        'program p'//nl// &
        'real :: ticks(2)'//nl// &
        'ticks(1)=-100.0'//nl// &
        'call cpu_time(ticks(2))'//nl// &
        'if(ticks(1)/=-100.0) error stop 1'//nl// &
        'if(abs(ticks(2))>huge(ticks(2)) .or. ticks(2)/=ticks(2)) error stop 2'//nl// &
        'end program'//nl
    type(program_t) :: p,bad
    type(diagnostic_t) :: d
    integer :: k,pc,e,s
    call compile_program(source,p,d)
    if(d%code/=0)then
        print *,d%message
        error stop 'CPU_TIME element source failed'
    end if
    pc=0
    do k=1,p%nc
        if(p%code(k)%op==op_timing_query)pc=k
    end do
    if(pc==0)error stop 'missing timing op'
    e=p%code(pc)%items(1)
    s=p%expressions(e)%symbol
    call execute_program(p,d)
    if(d%code/=0)then
        print *,d%message
        error stop 'CPU_TIME element execution failed'
    end if

    bad=p
    bad%expressions(e)%parenthesized=.true.
    call reject('parenthesized nondefinable destination')

    bad=p
    bad%expressions(e)%left=e
    call reject('cyclic selector metadata')

    bad=p
    bad%symbols(s)%is_target=.true.
    call reject('aliased owner metadata')

    bad=p
    bad%symbols(s)%upper_bound=40
    call reject('fixed bound cache differs from its declaration')

    bad=p
    bad%code(pc)%end_expr=e
    call reject('forged operation metadata')

    bad=p
    deallocate(bad%code(pc)%items)
    allocate(bad%code(pc)%items(0:0),source=e)
    call reject('noncanonical item table')

    print '(a)','PASS: CPU_TIME single-element write and six malformed timing guards'
contains
    subroutine reject(label)
        character(*),intent(in) :: label
        if(valid_timing_query(bad,bad%code(pc)))then
            print *,label
            error stop 'timing metadata proof accepted malformed instruction'
        end if
        d=diagnostic_t()
        call verify_frontend(source,bad,d)
        if(d%code==0)then
            print *,label
            error stop 'adapter accepted malformed timing instruction'
        end if
        d=diagnostic_t()
        call execute_program(bad,d)
        if(d%code/=2)then
            print *,label,d%code
            error stop 'runtime admitted malformed timing instruction'
        end if
    end subroutine
end program
