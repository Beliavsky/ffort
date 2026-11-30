! SPDX-License-Identifier: MIT
program test_component_read_frontend
    use fi_ir
    use fi_parser, only: parse_subset
    use fi_frontend, only: verify_frontend
    implicit none
    character(*),parameter::nl=new_line('a')
    character(*),parameter::source='module m'//nl//'type t'//nl// &
        'real(8),allocatable::x(:,:)'//nl//'contains'//nl// &
        'procedure :: ingest, refresh=>update'//nl//'end type'//nl//'contains'//nl// &
        'subroutine ingest(self)'//nl//'class(t),intent(inout)::self'//nl// &
        'character(:),allocatable::tokens(:)'//nl//'integer::status,j'//nl// &
        'j=1'//nl//'allocate(character(8)::tokens(2))'//nl// &
        'allocate(self%x(2,2))'//nl// &
        'read(tokens(j+1),*,iostat=status) self%x(j,2)'//nl//'end subroutine'//nl// &
        'subroutine update(self)'//nl//'class(t),intent(inout)::self'//nl// &
        'end subroutine'//nl//'end module'//nl//'program p'//nl//'end program'
    type(program_t)::p
    type(diagnostic_t)::d
    integer::j,k,r,e
    do j=0,8
        call parse_subset(source,p,d)
        if(d%code/=0)then
            if(allocated(d%message))print *,d%message
            error stop 'component READ fixture did not parse'
        end if
        r=0
        do k=1,p%nc
            if(p%code(k)%op==op_read_internal)r=k
        end do
        if(r==0)error stop 'component READ fixture metadata missing'
        e=p%code(r)%items(1)
        select case(j)
        case(1)
            p%code(r)%b=0
        case(2)
            p%expressions(e)%third=0
        case(3)
            p%expressions(e)%column=p%expressions(e)%column+1
        case(4)
            p%expressions(e)%third=p%expressions(e)%right
        case(5)
            p%derived_types(1)%binding_names(2)='update'
        case(6)
            p%derived_types(1)%binding_procedures(2)=p%derived_types(1)%binding_procedures(1)
        case(7)
            p%derived_types(1)%nbindings=1
        case(8)
            p%derived_types(1)%binding_columns(2)=p%derived_types(1)%binding_columns(2)+1
        end select
        call verify_frontend(source,p,d)
        if((d%code==0).neqv.(j==0))then
            print *, 'Unexpected component READ frontend result',j,d%code
            if(allocated(d%message))print *,d%message
            error stop 1
        end if
    end do
    print '(a)', 'PASS 9 component READ and binding frontend checks'
end program
