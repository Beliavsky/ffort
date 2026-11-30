! SPDX-License-Identifier: MIT
program test_scalar_callback_metadata_guards
    use fi_ir
    use fi_parser, only: parse_subset
    use fi_frontend, only: verify_frontend
    implicit none
    character(*), parameter :: nl = new_line('a')
    character(*), parameter :: callback = &
        'interface'//nl//'function fn(x)'//nl//'real, intent(in) :: x'//nl// &
        'real :: fn'//nl//'end function'//nl//'end interface'//nl
    character(*), parameter :: owner = &
        'subroutine relay(x,y,fn)'//nl//'real, intent(in) :: x'//nl// &
        'real, intent(out) :: y'//nl//callback
    character(*), parameter :: source = &
        'module api'//nl//'interface objective'//nl//'function square_rhs(x)'//nl// &
        'real, intent(in) :: x'//nl//'real :: square_rhs'//nl// &
        'end function'//nl//'end interface'//nl// &
        'interface'//nl//owner//'end subroutine'//nl//'end interface'//nl//'end module'//nl// &
        'function square_rhs(x)'//nl//'implicit none'//nl//'real, intent(in) :: x'//nl// &
        'real :: square_rhs'//nl//'square_rhs=x*x'//nl//'end function'//nl// &
        owner//'call receive(y,fn(x))'//nl//'contains'//nl//'subroutine receive(y,v)'//nl// &
        'real, intent(out) :: y'//nl//'real, intent(in) :: v'//nl//'y=v'//nl// &
        'end subroutine'//nl//'end subroutine'//nl// &
        'program p'//nl//'use api'//nl//'implicit none'//nl//'real :: y'//nl// &
        'call relay(2.0,y,square_rhs)'//nl//'if (y/=4.0) error stop 1'//nl//'end program'
    type(program_t) :: good, bad
    type(diagnostic_t) :: diag
    type(instruction_t) :: relay_call
    integer :: r, j

    call parse_subset(source,good,diag)
    call expect(diag%code==0,'parse')
    call verify_frontend(source,good,diag)
    call expect(diag%code==0,'source verification')
    call expect(imported_scalar_callback_slot(good,1,4)>0,'imported specific')
    call expect(scalar_subroutine_callback_slot(good,2)==3,'standalone callback slot')
    relay_call=good%code(good%procedures(2)%first)
    r=relay_call%items(2)
    call expect(valid_scalar_callback_actual_store(good,relay_call,r),'readonly actual store')

    bad=good
    bad%ng=size(bad%generics)+1
    do j=1,size(bad%generics)
        bad%generics(j)%name='unrelated'
    end do
    call expect(imported_scalar_callback_slot(bad,1,4)==0,'invalid generic capacity')
    bad=good
    deallocate(bad%generics)
    allocate(bad%generics(0:size(good%generics)-1),source=good%generics)
    call expect(imported_scalar_callback_slot(bad,1,4)==0,'invalid generic lower bound')
    bad=good
    deallocate(bad%procedures)
    call expect(.not.valid_scalar_callback_actual_store(bad,relay_call,r),'absent procedure table')
    allocate(bad%procedures(0:size(good%procedures)-1),source=good%procedures)
    call expect(.not.valid_scalar_callback_actual_store(bad,relay_call,r),'invalid procedure lower bound')
    call expect(scalar_subroutine_callback_slot(bad,2)==0,'invalid procedure owner')
    print '(a)','PASS: verified scalar callback and five malformed metadata cases'
contains
    subroutine expect(ok,label)
        logical,intent(in) :: ok
        character(*),intent(in) :: label
        if(ok)return
        print '(a)',label
        if(allocated(diag%message))print '(a)',diag%message
        error stop 1
    end subroutine
end program
