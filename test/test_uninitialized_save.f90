! SPDX-License-Identifier: MIT
program test_uninitialized_save
    use fi_ir
    use fi_parser, only: parse_subset
    use fi_frontend, only: verify_frontend
    use fi_runtime, only: execute_program
    implicit none
    character(*), parameter :: nl = new_line('a')
    character(*), parameter :: head = 'program p'//nl//'implicit none'//nl//'real::x'//nl// &
        'call probe(x)'//nl//'if (x /= 7.0) error stop 1'//nl//'contains'//nl// &
        'subroutine probe(r)'//nl//'real,intent(out)::r'//nl//'real,save::spare'//nl
    character(*), parameter :: tail = 'r=spare'//nl//'end subroutine'//nl//'end program'
    character(*), parameter :: good = head//'spare=7.0'//nl//tail
    character(*), parameter :: undefined = head//tail
    type(program_t) :: p
    type(diagnostic_t) :: d
    integer :: i, j, s, step

    call parse_subset(undefined,p,d)
    call require_ok('undefined source parse')
    call verify_frontend(undefined,p,d)
    call require_ok('undefined source verification')
    call execute_program(p,d)
    if(d%code/=2) error stop 'First read did not fail at runtime'
    if(.not.allocated(d%message)) error stop 'Missing undefined-variable diagnostic'
    if(index(d%message,'uninitialized')==0.and.index(d%message,'undefined')==0) then
        print *, d%message
        error stop 'Unexpected first-read diagnostic'
    end if
    d=diagnostic_t()
    call check_undefined('integer')
    call check_undefined('logical')
    call check_undefined('character(4)')
    call check_undefined('complex')
    do step=1,2
        do i=0,7
            d=diagnostic_t()
            call parse_subset(good,p,d)
            call require_ok('good source parse')
            s=0
            do j=1,p%ns
                if(p%symbols(j)%name=='spare') s=j
            end do
            if(s==0) error stop 'Missing SAVE descriptor'
            select case(i)
            case(1); p%symbols(s)%initializer_expr=-1
            case(2); p%symbols(s)%parameter_ready=.true.
            case(3); p%symbols(s)%constant_value%tag=ty_real
            case(4); p%symbols(s)%constant_value%s='bad'
            case(5); allocate(p%symbols(s)%constant_values(0))
            case(6); p%symbols(s)%lexical_block=1
            case(7); p%symbols(s)%is_target=.true.
            end select
            if(step==1) then
                call verify_frontend(good,p,d)
            else
                call execute_program(p,d)
            end if
            if(i==0) then
                call require_ok('valid descriptor')
            else if(d%code==0) then
                print *, step,i
                error stop 'Invalid SAVE descriptor accepted'
            end if
        end do
    end do
    print '(a)', 'PASS: undefined first read, plus SAVE adapter and runtime descriptor checks'
contains
    subroutine check_undefined(decl)
        character(*), intent(in) :: decl
        character(:), allocatable :: source
        source='program p'//nl//'implicit none'//nl//'call probe()'//nl//'contains'//nl// &
               'subroutine probe()'//nl//decl//', save :: entry'//nl//'print *, entry'//nl//'end subroutine'//nl//'end program'
        call parse_subset(source,p,d)
        call require_ok(decl//' undefined parser')
        call verify_frontend(source,p,d)
        call require_ok(decl//' undefined frontend')
        call execute_program(p,d)
        if(d%code/=2.or..not.allocated(d%message)) error stop 'Expected undefined SAVE diagnostic'
        if(index(d%message,'uninitialized')==0.and.index(d%message,'undefined')==0) error stop 'Wrong undefined diagnostic'
        d=diagnostic_t()
    end subroutine
    subroutine require_ok(context)
        character(*), intent(in) :: context
        if(d%code==0) return
        print *, context
        if(allocated(d%message)) print *,d%message
        error stop 'Uninitialized SAVE regression'
    end subroutine
end program
