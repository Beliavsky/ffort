! SPDX-License-Identifier: MIT
program test_rank1_function_callback_effects
    use fi_ir
    use fi_parser, only: parse_subset
    implicit none
    character(*), parameter :: nl = new_line('a')
    character(*), parameter :: src = 'program probe'//nl//'implicit none'//nl//'interface'//nl// &
        'function whole(x)'//nl//'real, intent(in), dimension(:) :: x'//nl// &
        'real, dimension(size(x)) :: whole'//nl//'end function'//nl//'end interface'//nl// &
        'interface'//nl//'function smooth(x)'//nl//'real(8), intent(in), dimension(:) :: x'//nl// &
        'real(8), dimension(size(x)) :: smooth'//nl//'end function'//nl//'end interface'//nl// &
        'interface'//nl//'function writes(x)'//nl//'real, intent(in), dimension(:) :: x'//nl// &
        'real, dimension(size(x)) :: writes'//nl//'end function'//nl//'end interface'//nl//'end program'//nl// &
        'function whole(x)'//nl//'implicit none'//nl//'real, intent(in), dimension(:) :: x'//nl// &
        'real, dimension(size(x)) :: whole'//nl//'whole = x + sum(x)'//nl//'end function'//nl// &
        'function smooth(x)'//nl//'implicit none'//nl//'real(8), intent(in), dimension(:) :: x'//nl// &
        'real(8), dimension(size(x)) :: smooth'//nl//'smooth = 0.5_8*(1.0_8+erf(x))'//nl//'end function'//nl// &
        'function writes(x)'//nl//'implicit none'//nl//'real, intent(in), dimension(:) :: x'//nl// &
        'real, dimension(size(x)) :: writes'//nl//'print *, 7'//nl//'writes = x'//nl//'end function'//nl// &
        'function hidden(x)'//nl//'implicit none'//nl//'real, intent(in), dimension(:) :: x'//nl// &
        'real, dimension(size(x)) :: hidden'//nl//'hidden = x'//nl//'end function'
    type(program_t) :: p, bad
    type(diagnostic_t) :: diag
    integer :: f, g, h, w, pc, root, r, d, i
    call parse_subset(src,p,diag)
    call expect(diag%code==0,'parse')
    f=find('whole'); g=find('smooth'); h=find('hidden'); w=find('writes')
    call expect(main_rank1_function_interface_target(p,f)>0,'visible whole')
    call expect(rank1_real_function_callback_body(p,f,4),'closed REAL(4) whole body')
    call expect(rank1_real_function_callback_body(p,g,8),'closed REAL(8) smooth body')
    call expect(.not.rank1_real_function_callback_body(p,g,4),'wrong active kind')
    call expect(rank1_real_function_callback_target(p,h,4),'hidden shape is eligible')
    call expect(.not.rank1_real_function_callback_body(p,h,4),'hidden target is not authorized')
    call expect(rank1_real_function_callback_target(p,w,4),'writes shape is eligible')
    call expect(.not.rank1_real_function_callback_body(p,w,4),'I/O cannot execute')
    pc=p%procedures(f)%first; root=p%code(pc)%a
    r=p%procedures(f)%result_symbol; d=p%procedures(f)%args(1)
    do i=1,9
        bad=p
        select case(i)
        case(1)
            bad%code(pc)%symbol=d
        case(2)
            bad%code(pc)%b=root
        case(3)
            bad%code(pc)%op=op_print
        case(4)
            bad%code(pc)%end_expr=1
        case(5)
            bad%expressions(root)%left=root
        case(6)
            bad%expressions(bad%expressions(root)%left)%symbol=r
        case(7)
            bad%expressions(bad%expressions(root)%right)%op='count'
        case(8)
            bad%expressions(bad%expressions(root)%right)%kind=ex_user_call
        case(9)
            bad%expressions(bad%expressions(root)%right)%args(1)=p%ne+1
        end select
        call expect(.not.rank1_real_function_callback_body(bad,f,4),'forged body or expression')
    end do
    print '(a)','PASS: closed array-valued callback target and 12 rejected effect, identity and graph cases'
contains
    integer function find(name) result(index)
        character(*), intent(in) :: name
        do index=1,p%np
            if(p%procedures(index)%name==name)return
        end do
        call expect(.false.,'missing '//name)
    end function
    subroutine expect(ok,label)
        logical, intent(in) :: ok
        character(*), intent(in) :: label
        if(ok)return
        print '(a)',label
        if(allocated(diag%message))print '(a)',diag%message
        error stop 1
    end subroutine
end program
