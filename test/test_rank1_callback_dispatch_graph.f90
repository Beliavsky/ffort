! SPDX-License-Identifier: MIT
program test_rank1_callback_dispatch_graph
    use fi_ir
    use fi_parser, only: parse_subset
    implicit none
    character(*),parameter :: nl=new_line('a')
    character(*),parameter :: src='subroutine relay(x,func)'//nl//'implicit none'//nl// &
        'real, dimension(:), intent(in) :: x'//nl//'interface'//nl// &
        'function func(y)'//nl//'implicit none'//nl//'real, dimension(:), intent(in) :: y'//nl// &
        'real, dimension(size(y)) :: func'//nl//'end function'//nl//'end interface'//nl// &
        'real :: scratch(size(x))'//nl//'scratch(:)=func(x(:))'//nl// &
        'end subroutine'//nl//'program probe'//nl//'implicit none'//nl//'end program'
    type(program_t) :: p,bad
    type(diagnostic_t) :: diag
    integer :: pc,r,a,n
    call parse_subset(src,p,diag)
    call expect(diag%code==0,'parse')
    pc=p%procedures(1)%first
    r=p%code(pc)%a
    call expect(valid_rank1_callback_expr(p,r),'valid callback expression')
    call expect(valid_rank1_callback_store(p,p%code(pc),r),'valid local full-vector destination')
    call expect(valid_callback_graph(p),'valid graph')
    a=p%expressions(r)%args(1)
    do n=1,9
        bad=p
        select case(n)
        case(1)
            bad%expressions(r)%args(1)=r
        case(2)
            bad%expressions(r)%symbol=p%procedures(1)%args(1)
        case(3)
            bad%expressions(r)%real_kind=8
        case(4)
            bad%expressions(a)%stride=1
        case(5)
            bad%expressions(a)%left=1
        case(6)
            bad%code(pc)%symbol=p%procedures(1)%args(1)
        case(7)
            bad%code(pc)%op=op_print
        case(8)
            bad%code(pc)%b=a
        case(9)
            bad%symbols(bad%code(pc)%symbol)%upper_expr=r
        end select
        call expect(.not.valid_callback_graph(bad),'reject forged use')
    end do
    print '(a)','PASS: dedicated rank-one callback expression and nine forged shape/use cases'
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
