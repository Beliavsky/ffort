! SPDX-License-Identifier: MIT
program test_intrinsic_generics_adapter
    use fi_ir
    use fi_parser,only:parse_subset
    use fi_frontend,only:verify_frontend
    implicit none
    type(program_t)::p
    type(diagnostic_t)::d
    character(*),parameter::nl=new_line('a')
    character(*),parameter::source='module ext'//nl//'implicit none'//nl//'private'//nl// &
        'public :: int'//nl//'interface int'//nl//'module procedure custom'//nl//'end interface'//nl// &
        'contains'//nl//'integer function custom(a)'//nl//'character(*), intent(in) :: a'//nl// &
        'custom=len(a)'//nl//'end function'//nl//'end module'//nl//'program driver'//nl// &
        'use ext, only: int'//nl//'implicit none'//nl//'print *, int("abc"), int(4.25)'//nl//'end program'
    integer::i,j,custom_call,intrinsic_call
    do j=1,4
        call parse_subset(source,p,d)
        call require(d%code==0,'parse valid extension')
        custom_call=0;intrinsic_call=0
        do i=1,p%ne
            if(p%expressions(i)%kind==ex_user_call.and.p%expressions(i)%generic_id>0)custom_call=i
            if(p%expressions(i)%kind==ex_call.and.p%expressions(i)%op=='int')intrinsic_call=i
        end do
        call require(custom_call>0.and.intrinsic_call>0,'both dispatch variants')
        select case(j)
        case(2)
            p%expressions(custom_call)%kind=ex_call;p%expressions(custom_call)%symbol=0
            p%expressions(custom_call)%generic_id=0;p%expressions(custom_call)%op='int'
        case(3)
            p%expressions(intrinsic_call)%generic_id=1
        case(4)
            p%expressions(intrinsic_call)%args(1)=p%expressions(custom_call)%args(1)
        end select
        call verify_frontend(source,p,d)
        call require((d%code==0).eqv.(j==1),'adapter validates independent generic dispatch')
    end do
    print *, 'PASS: intrinsic extension dispatch and 3 rejected mutations'
contains
    subroutine require(ok,label)
        logical,intent(in)::ok
        character(*),intent(in)::label
        if(ok)return
        print *, 'FAIL: ',label
        if(allocated(d%message))print *,d%message
        error stop 1
    end subroutine
end program
