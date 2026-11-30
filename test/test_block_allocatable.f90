! SPDX-License-Identifier: MIT
program test_block_allocatable
    use, intrinsic :: iso_fortran_env, only:int64
    use fi_ir
    use fi_parser, only:parse_subset
    use fi_frontend, only:verify_frontend
    use fi_runtime, only:execute_program
    implicit none
    character(*),parameter::nl=new_line('a')
    character(*),parameter::source='program p'//nl//'implicit none'//nl// &
        'integer::i'//nl//'integer,allocatable::survivor(:)'//nl// &
        'do i=1,3'//nl//'outer:block'//nl//'integer,allocatable::a(:),b(:)'//nl// &
        'if(allocated(a).or.allocated(b))error stop 1'//nl// &
        'allocate(a(2),b(0))'//nl//'if(size(b)/=0)error stop 2'//nl// &
        'a=i'//nl//'a=[a,i+1]'//nl//'if(size(a)/=3)error stop 3'//nl// &
        'call move_alloc(a,survivor)'//nl//'if(allocated(a))error stop 4'//nl// &
        'exit outer'//nl//'end block outer'//nl//'end do'//nl// &
        'if(.not.allocated(survivor))error stop 5'//nl// &
        'if(sum(survivor)/=10)error stop 6'//nl//'end program'
    type(program_t)::p,bad,q
    type(diagnostic_t)::d
    integer::checks=0,k,j,s,group_head,constructor,index_root,sibling
    character(32)::cap,near_cap
    character(:),allocatable::resource
    write(cap,'(i0)')max_array_elements
    write(near_cap,'(i0)')max_array_elements-1
    d=diagnostic_t();call parse_subset(source,p,d)
    call expect(d%code==0,'allocatable BLOCK baseline parse')
    d=diagnostic_t();call verify_frontend(source,p,d)
    call expect(d%code==0,'allocatable BLOCK baseline frontend')
    d=diagnostic_t();call execute_program(p,d,max_steps=100000_int64)
    call expect(d%code==0,'reentry, zero-sized allocation, resize and MOVE_ALLOC survivor')
    s=0;group_head=0
    do j=1,p%ns
        if(p%symbols(j)%lexical_block>0.and.p%symbols(j)%name=='a')s=j
    end do
    do j=1,p%nc
        if(p%code(j)%op==op_allocate.and.p%code(j)%d==1)group_head=j
    end do
    call expect(s>0.and.group_head>0,'mutation roots located')
    do k=1,9
        bad=p
        select case(k)
        case(1);bad%symbols(s)%typ=ty_character;bad%symbols(s)%character_len=1
        case(2);bad%symbols(s)%rank=0
        case(3);bad%symbols(s)%is_pointer=.true.
        case(4);bad%symbols(s)%is_target=.true.
        case(5);bad%symbols(s)%is_saved=.true.
        case(6);bad%symbols(s)%is_automatic=.true.
        case(7);bad%symbols(s)%typ=ty_derived_base+1
        case(8);bad%code(group_head+1)%lexical_block=0
        case(9);bad%symbols(s)%is_parameter=.true.
        end select
        if(k==8)call expect(.not.valid_allocation_group(bad,group_head),'allocation group lexical ownership')
        d=diagnostic_t();call verify_frontend(source,bad,d)
        call expect(d%code/=0,'source verifier rejects altered BLOCK allocatable metadata')
        d=diagnostic_t();call execute_program(bad,d,max_steps=100000_int64)
        call expect(d%code/=0,'runtime rejects altered BLOCK allocatable metadata')
    end do
    ! Entering fixed BLOCK storage must charge already-live dynamic storage.
    resource='program p'//nl//'implicit none'//nl//'integer,allocatable::a(:)'//nl// &
        'allocate(a('//trim(near_cap)//'))'//nl//'block'//nl//'integer::b(2)'//nl// &
        'b=1'//nl//'end block'//nl//'end program'
    call parse_resource(resource)
    d=diagnostic_t();call execute_program(q,d,max_steps=100000_int64)
    call expect(d%code/=0,'combined dynamic and fixed BLOCK cap rejects')
    if(allocated(d%message))call expect(index(d%message,'element limit')>0,'combined cap diagnostic')
    ! A released dynamic BLOCK allocation must not pollute the next entry's
    ! fixed-storage accounting. The second allocation exactly fills the pool.
    resource='program p'//nl//'implicit none'//nl//'block'//nl// &
        'integer,allocatable::a(:)'//nl//'allocate(a(4))'//nl//'end block'//nl// &
        'block'//nl//'integer::b('//trim(cap)//')'//nl//'end block'//nl//'end program'
    call parse_resource(resource)
    d=diagnostic_t();call execute_program(q,d,max_steps=100000_int64)
    call expect(d%code==0,'dynamic BLOCK release permits full-cap fixed reuse')
    ! Allocatable dummy startup copies are counted before invocation, but can
    ! shrink/deallocate. A later fixed BLOCK uses actual live storage, not that
    ! stale startup count.
    resource='program p'//nl//'implicit none'//nl//'integer,allocatable::a(:)'//nl// &
        'allocate(a(4))'//nl//'call release(a)'//nl//'if(allocated(a))error stop 1'//nl// &
        'contains'//nl//'subroutine release(x)'//nl//'integer,allocatable,intent(inout)::x(:)'//nl// &
        'deallocate(x)'//nl//'block'//nl//'integer::b('//trim(cap)//')'//nl// &
        'end block'//nl//'end subroutine'//nl//'end program'
    call parse_resource(resource)
    d=diagnostic_t();call execute_program(q,d,max_steps=100000_int64)
    call expect(d%code==0,'deallocated dummy does not falsely consume fixed BLOCK budget')
    ! Constructor indices have their constructor's BLOCK identity, while the
    ! declared control symbol may legally belong to an ancestor/host scope.
    resource='program p'//nl//'implicit none'//nl//'integer::i'//nl//'i=99'//nl// &
        'block'//nl//'integer::j'//nl//'j=0'//nl//'end block'//nl// &
        'block'//nl//'integer,allocatable::a(:)'//nl//'a=[(i,i=1,3)]'//nl// &
        'if(i/=99)error stop 1'//nl//'if(sum(a)/=6)error stop 2'//nl// &
        'end block'//nl//'end program'
    call parse_resource(resource)
    d=diagnostic_t();call execute_program(q,d,max_steps=100000_int64)
    call expect(d%code==0,'constructor may use host control symbol without changing it')
    constructor=0;index_root=0;sibling=0
    do j=1,q%ne
        if(q%expressions(j)%kind==ex_constructor_do)constructor=j
        if(q%expressions(j)%kind==ex_constructor_index)index_root=j
    end do
    do j=1,q%ns
        if(q%symbols(j)%name=='j')sibling=j
    end do
    call expect(min(constructor,index_root,sibling)>0,'constructor lexical mutation roots')
    do k=1,3
        bad=q
        select case(k)
        case(1);bad%expressions(index_root)%lexical_block=1
        case(2);bad%expressions(index_root)%lexical_block=0
        case(3)
            bad%expressions(constructor)%symbol=sibling
            bad%expressions(index_root)%symbol=sibling
        end select
        d=diagnostic_t();call verify_frontend(resource,bad,d)
        call expect(d%code/=0,'frontend rejects forged constructor lexical owner/control')
        d=diagnostic_t();call execute_program(bad,d,max_steps=100000_int64)
        call expect(d%code/=0,'runtime rejects forged constructor lexical owner/control')
    end do
    d=diagnostic_t();call execute_program(p,d,max_steps=100000_int64)
    call expect(d%code==0,'healthy retry after rejected IR and resource failure')
    print *,'BLOCK ALLOCATABLE native checks:',checks
contains
    subroutine parse_resource(text)
        character(*),intent(in)::text
        d=diagnostic_t();call parse_subset(text,q,d)
        call expect(d%code==0,'resource fixture parse')
    end subroutine
    subroutine expect(ok,label)
        logical,intent(in)::ok
        character(*),intent(in)::label
        checks=checks+1
        if(ok)return
        print *,label,'mutation=',k
        if(allocated(d%message))print *,d%message
        error stop 1
    end subroutine
end program
