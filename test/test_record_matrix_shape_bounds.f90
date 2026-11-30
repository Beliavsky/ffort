! SPDX-License-Identifier: MIT
program test_record_matrix_shape_bounds
    use fi_ir, only: program_t, diagnostic_t, valid_readonly_record_matrix_size_bound
    use fi_parser, only: parse_subset
    use fi_frontend, only: verify_frontend
    use fi_runtime, only: execute_program
    implicit none
    type(program_t) :: prog, changed
    type(diagnostic_t) :: diag
    integer :: i, target, other, root, root2, owner, base, axis, axis2, trial
    character, parameter :: nl=achar(10)
    character(*), parameter :: source='module shapes'//nl//'implicit none'//nl// &
        'type stamp'//nl//'integer :: code=1'//nl//'end type'//nl//'contains'//nl// &
        'subroutine inspect(mat,other)'//nl//'type(stamp), intent(in) :: mat(:,:),other(:,:)'//nl// &
        'logical :: good_(size(mat,1),size(mat,1))'//nl//'good_=.true.'//nl// &
        'if(count(good_)/=4) error stop 1'//nl//'end subroutine'//nl//'end module'//nl// &
        'program demo'//nl//'use shapes'//nl//'implicit none'//nl//'type(stamp), allocatable :: a(:,:),b(:,:)'//nl// &
        'allocate(a(2,3),b(2,3))'//nl//'call inspect(a,b)'//nl//'end program'

    trial=0
    call parse_subset(source,prog,diag)
    call expect(diag%code==0,'recognizer admits literal SIZE bounds')
    call verify_frontend(source,prog,diag)
    call expect(diag%code==0,'independent source and membership proof')
    call execute_program(prog,diag)
    call expect(diag%code==0,'runtime allocates expected intrinsic local shape')
    target=0;other=0
    do i=1,prog%ns
        if(prog%symbols(i)%name=='good_')target=i
        if(prog%symbols(i)%name=='other')other=i
    end do
    call expect(min(target,other)>0,'locate declaration and alternate matrix')
    root=prog%symbols(target)%upper_expr
    root2=prog%symbols(target)%upper_expr2
    owner=prog%symbols(target)%scope
    call expect(min(root,root2,owner)>0,'locate dimensions and owner procedure')
    call expect(valid_readonly_record_matrix_size_bound(prog,root,owner,target),'canonical finalized matrix bound')
    base=prog%expressions(root)%args(1)
    axis=prog%expressions(root)%args(2)
    axis2=prog%expressions(root2)%args(2)
    do trial=1,6
        changed=prog
        select case(trial)
        case(1)
            changed%procedures(owner)%args(1)=other
            call expect(.not.valid_readonly_record_matrix_size_bound(changed,root,owner,target), &
                        'grammar-only admission cannot substitute finalized argument membership')
        case(2)
            changed%expressions(base)%symbol=other
        case(3)
            changed%expressions(axis)%value%i=2
        case(4)
            changed%expressions(axis)%line=prog%expressions(axis2)%line
            changed%expressions(axis)%column=prog%expressions(axis2)%column
        case(5)
            changed%expressions(root)%parenthesized=.true.
        case(6)
            changed%expressions(base)%symbol=target
            call expect(.not.valid_readonly_record_matrix_size_bound(changed,root,owner,target), &
                        'self dependency is not permitted')
        end select
        diag=diagnostic_t()
        call verify_frontend(source,changed,diag)
        call expect(diag%code/=0,'adapter rejects forged matrix shape metadata or source slot')
    end do
    print '(a)','PASS: exact matrix SIZE declaration and six forged-IR controls'
contains
    subroutine expect(ok,message)
        logical, intent(in) :: ok
        character(*), intent(in) :: message
        if(ok)return
        print *,trial,message
        if(allocated(diag%message))print *,diag%message
        error stop 1
    end subroutine
end program
