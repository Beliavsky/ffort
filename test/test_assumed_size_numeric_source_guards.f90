! SPDX-License-Identifier: MIT
program test_assumed_size_numeric_source_guards
    use, intrinsic :: iso_fortran_env, only: error_unit
    use fi_ir
    use fi_parser, only: parse_subset
    use fi_frontend, only: verify_frontend
    implicit none
    character(*),parameter :: nl=new_line('a')
    character(*),parameter :: source='module m'//nl//'implicit none'//nl//'contains'//nl// &
        'subroutine scale(vec,n)'//nl//'real, dimension(*), intent(inout) :: vec'//nl// &
        'integer,intent(in)::n'//nl//'integer::i'//nl// &
        'do i=1,n'//nl//'vec(i)=vec(i)+2.0'//nl//'end do'//nl// &
        'end subroutine'//nl//'end module'//nl// &
        'program demo'//nl//'use m, only: scale'//nl//'implicit none'//nl// &
        'real :: primary(-2:0), spare(-2:0)'//nl// &
        'primary=[1.0,2.0,3.0]'//nl//'spare=[4.0,5.0,6.0]'//nl// &
        'call scale(n=2,vec=primary)'//nl//"write(*,'(3f5.1)')primary"//nl//'end program'
    type(program_t)::p,bad
    type(diagnostic_t)::d
    integer::j,trial,formal,alternate,pc,store,loaded,root
    trial=0
    call parse_subset(source,p,d)
    call expect(d%code==0,'parse actual and DIMENSION(*)')
    call verify_frontend(source,p,d)
    call expect(d%code==0,'independently check declaration, selector and keyword actual')
    formal=0;alternate=0;pc=0;store=0;loaded=0
    do j=1,p%ns
        if(p%symbols(j)%assumed_size)formal=j
        if(p%symbols(j)%name=='spare')alternate=j
    end do
    call expect(min(formal,alternate)>0,'formal and companion symbols present')
    do j=1,p%nc
        if(p%code(j)%op==op_call)pc=j
        if(p%code(j)%op==op_assign.and.p%code(j)%symbol==formal)store=j
    end do
    do j=1,p%ne
        if(p%expressions(j)%kind==ex_element.and.p%expressions(j)%symbol==formal)loaded=j
    end do
    call expect(min(pc,store,loaded)>0,'actual and both indexed uses retained')
    root=p%code(pc)%items(1)
    call expect(valid_assumed_size_numeric_actual(p,root,formal,0),'whole fixed actual')
    do trial=1,8
        bad=p
        select case(trial)
        case(1)
            bad%expressions(root)%symbol=alternate
        case(2)
            bad%expressions(root)%column=bad%expressions(root)%column+1
        case(3)
            bad%expressions(root)%parenthesized=.true.
        case(4)
            bad%symbols(formal)%upper_bound=3
        case(5)
            bad%symbols(formal)%assumed_size=.false.
            bad%symbols(formal)%assumed_shape=.true.
        case(6)
            bad%code(store)%b=0
        case(7)
            bad%expressions(loaded)%kind=ex_variable
        case(8)
            bad%expressions(loaded)%scope=0
        end select
        if(trial<=2)call expect(valid_assumed_size_numeric_actual(bad,root,formal,0), &
            'different same-shape backing or source position survives structural proof')
        d=diagnostic_t()
        call verify_frontend(source,bad,d)
        call expect(d%code/=0,'reject altered source identity, metadata or indexing')
    end do
    print '(a)','PASS: eight assumed-size numeric source mutations'
contains
    subroutine expect(ok,message)
        logical,intent(in)::ok
        character(*),intent(in)::message
        if(ok)return
        write(error_unit,'(a,i0,2a)')'case ',trial,': ',message
        if(allocated(d%message))write(error_unit,'(a)')d%message
        stop 1
    end subroutine
end program
