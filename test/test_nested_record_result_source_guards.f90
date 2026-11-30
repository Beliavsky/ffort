! SPDX-License-Identifier: MIT
program test_nested_record_result_source_guards
    use, intrinsic :: iso_fortran_env, only: error_unit
    use fi_ir
    use fi_parser, only: parse_subset
    use fi_frontend, only: verify_frontend
    implicit none
    character(*),parameter :: nl=new_line('a')
    character(*),parameter :: source='module m'//nl//'implicit none'//nl// &
        'type leaf'//nl//'integer::key=0'//nl//'end type'//nl// &
        'type pair'//nl//'type(leaf)::left_child,right_child'//nl//'integer::tag=7'//nl//'end type'//nl// &
        'contains'//nl//'function make_pair(src_a,src_b) result(joined)'//nl// &
        'type(leaf),intent(in)::src_a(:),src_b(:)'//nl//'type(pair)::joined(size(src_a))'//nl// &
        'joined%left_child=src_a'//nl//'joined%right_child= & ! continue the second source'//nl//'   src_b'//nl// &
        'end function'//nl//'end module'//nl// &
        'program p'//nl//'use m,only:leaf,pair,make_pair'//nl//'implicit none'//nl// &
        'type(leaf),allocatable::seed_a(:),seed_b(:)'//nl//'type(pair),allocatable::output(:)'//nl// &
        'allocate(seed_a(-1:0))'//nl//'allocate(seed_b(6:7))'//nl//'seed_a(-1)%key=11'//nl//'seed_b(6)%key=29'//nl// &
        'output=make_pair(seed_a,seed_b)'//nl// &
        "write(*,'(3i4)')output(1)%left_child%key,output(1)%right_child%key,output(1)%tag"//nl// &
        'end program'
    type(program_t):: p,bad
    type(diagnostic_t):: d
    integer :: trial,s,result_symbol,sz,sz_arg,first,second,a,b,j
    trial=0
    call parse_subset(source,p,d)
    call expect(d%code==0,'parser admits explicit nested result and both projected copies')
    call verify_frontend(source,p,d)
    call expect(d%code==0,'independent producer agrees for both projected occurrences')
    first=0;second=0;result_symbol=0
    do j=1,p%nc
        if(.not.valid_record_result_projection(p,p%code(j)))cycle
        if(first==0)then
            first=j;result_symbol=p%code(j)%symbol
        else
            second=j
        end if
    end do
    call expect(min(first,second,result_symbol)>0,'both canonical instructions available')
    a=p%code(first)%a;b=p%code(second)%a
    sz=p%symbols(result_symbol)%upper_expr;sz_arg=p%expressions(sz)%args(1)
    s=p%code(first)%scope
    call expect(a/=b.and.p%code(first)%component/=p%code(second)%component,'same-type inputs and children retain distinct identities')
    do trial=1,8
        bad=p
        select case(trial)
        case(1)
            bad%code(first)%component=bad%code(second)%component
        case(2)
            bad%code(first)%a=b
        case(3)
            bad%expressions(a)%symbol=bad%expressions(b)%symbol
        case(4)
            bad%expressions(sz_arg)%symbol=bad%expressions(b)%symbol
        case(5)
            bad%expressions(sz_arg)%column=bad%expressions(sz_arg)%column+1
        case(6)
            bad%code(first)%column=bad%code(first)%column+1
        case(7)
            bad%code(second)%op=op_assign
        case(8)
            bad%expressions(b)%parenthesized=.true.
        end select
        if(trial<=3)call expect(valid_record_result_projection(bad,bad%code(first)), &
                                'same-type replacement survives structural predicate')
        if(trial==4.or.trial==5)call expect(valid_explicit_record_result_shape(bad,result_symbol,s), &
                                           'valid shape metadata alone is insufficient')
        d=diagnostic_t()
        call verify_frontend(source,bad,d)
        call expect(d%code/=0,'reject forged projection target/source or SIZE source')
    end do
    print '(a)','PASS: eight explicit nested record RESULT source guard mutations'
contains
    subroutine expect(ok,description)
        logical,intent(in)::ok
        character(*),intent(in)::description
        if(ok)return
        write(error_unit,'(a,i0,2a)')'case ',trial,': ',description
        if(allocated(d%message))write(error_unit,'(a)')d%message
        stop 1
    end subroutine
end program
