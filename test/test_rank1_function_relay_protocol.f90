! SPDX-License-Identifier: MIT
program test_rank1_function_relay_protocol
    use fi_ir
    use fi_parser, only: parse_subset
    implicit none
    character(*),parameter :: nl=new_line('a')
    character(*),parameter :: callback_decl='interface'//nl//'function func(y)'//nl// &
        'real, dimension(:), intent(in) :: y'//nl//'real, dimension(size(y)) :: func'//nl// &
        'end function'//nl//'end interface'//nl
    character(*),parameter :: inputs='real, dimension(:), intent(inout) :: x'//nl// &
        'real, intent(out) :: d,p'//nl
    character(*),parameter :: src='module exposed'//nl//'implicit none'//nl//'interface'//nl// &
        'subroutine relay(x,func,d,p)'//nl//inputs//callback_decl//'end subroutine'//nl// &
        'end interface'//nl//'end module'//nl//'subroutine relay(x,func,d,p)'//nl// &
        'implicit none'//nl//inputs//callback_decl//'d=0.0'//nl//'p=1.0'//nl//'end subroutine'//nl// &
        'program probe'//nl//'implicit none'//nl//'end program'
    type(program_t) :: prog,bad
    type(diagnostic_t) :: diag
    type(module_external_interface_t) :: row,other
    integer :: f,r,k,b,i
    call parse_subset(src,prog,diag)
    call expect(diag%code==0,'parse')
    r=module_external_interface_slot(prog,1,'relay')
    call expect(r>0,'find relay row')
    row=prog%module_external_interfaces(r)
    f=1
    call expect(prog%np==1.and.prog%procedures(f)%name=='relay','find standalone definition')
    call expect(rank1_function_relay_prototype_slot(row)==2,'exact module ABI')
    call expect(rank1_function_relay_matches(prog,row,f),'matching standalone ABI')
    call expect(row%target==f,'bound relay definition')
    call expect(valid_module_external_interfaces(prog),'verified module interface metadata')
    do i=1,7
        other=row
        select case(i)
        case(1)
            other%intents(1)=1
        case(2)
            other%attributes(1)=ibset(0,prototype_pointer)
        case(3)
            other%ranks(3)=1
        case(4)
            other%kinds(4)=8
        case(5)
            other%callbacks(1)%argument=1
        case(6)
            other%callbacks(1)%names(1)='z'
        case(7)
            other%names(3)='unrelated'
        end select
        call expect(.not.rank1_function_relay_matches(prog,other,f),'reject mismatched prototype')
    end do
    b=prog%procedures(f)%args(2)
    k=prog%symbols(b)%callback_signature
    bad=prog
    bad%callback_signatures(k)%vector_prototype%name='elsewhere'
    call expect(.not.rank1_function_relay_matches(bad,row,f),'reject unrelated inline symbol')
    print '(a)','PASS: exact four-slot array callback relay and eight malformed contracts'
contains
    subroutine expect(ok,label)
        logical,intent(in)::ok
        character(*),intent(in)::label
        if(ok)return
        print '(a)',label
        if(allocated(diag%message))print '(a)',diag%message
        error stop 1
    end subroutine
end program
