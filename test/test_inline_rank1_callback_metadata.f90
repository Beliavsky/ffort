! SPDX-License-Identifier: MIT
program test_inline_rank1_callback_metadata
    use fi_ir
    use fi_parser, only: parse_subset
    implicit none
    character(*),parameter :: nl=new_line('a')
    character(*),parameter :: src='subroutine relay(x,func)'//nl//'implicit none'//nl// &
        'real, dimension(:), intent(in) :: x'//nl//'interface'//nl// &
        'function func(y)'//nl//'implicit none'//nl//'real, dimension(:), intent(in) :: y'//nl// &
        'real, dimension(size(y)) :: func'//nl//'end function'//nl//'end interface'//nl// &
        'end subroutine'//nl//'program probe'//nl//'implicit none'//nl//'end program'
    type(program_t) :: p,bad
    type(diagnostic_t) :: diag
    integer :: f,d,k,n
    call parse_subset(src,p,diag)
    call expect(diag%code==0,'parse inline source')
    call expect(p%np==1,'single real procedure; prototype is not code')
    f=1
    d=p%procedures(f)%args(2)
    k=p%symbols(d)%callback_signature
    call expect(valid_callback_dummy(p,d),'valid dummy and declaration')
    call expect(valid_callback_graph(p),'valid declaration-only graph')
    do n=1,8
        bad=p
        select case(n)
        case(1)
            deallocate(bad%callback_signatures(k)%vector_prototype)
        case(2)
            bad%callback_signatures(k)%vector_prototype%target=f
        case(3)
            bad%callback_signatures(k)%vector_prototype%intents(1)=3
        case(4)
            bad%callback_signatures(k)%vector_prototype%kinds(module_external_result_slot)=8
        case(5)
            bad%callback_signatures(k)%vector_prototype%extent_words(1,1,module_external_result_slot)= &
                -prototype_size_base-4
        case(6)
            bad%callback_signatures(k)%vector_prototype%column=2
        case(7)
            bad%callback_signatures(k)%name='x'
        case(8)
            bad%procedures(f)%args(1)=d
        end select
        call expect(.not.valid_callback_dummy(bad,d),'reject forged inline declaration')
        call expect(.not.valid_callback_graph(bad),'reject forged graph')
    end do
    print '(a)','PASS: exact inline array callback declaration and eight forged metadata cases'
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
