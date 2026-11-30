! SPDX-License-Identifier: MIT
program test_standalone_dimension_source_guards
    use, intrinsic :: iso_fortran_env, only: error_unit
    use fi_ir
    use fi_parser, only: parse_subset
    use fi_frontend, only: verify_frontend
    implicit none
    character(*),parameter :: nl=new_line('a')
    character(*),parameter :: source='module m'//nl//'implicit none'//nl//'contains'//nl// &
        'subroutine update(nx, nn, prefix, matrix)'//nl//'integer,intent(in)::nx, nn'//nl// &
        'real,intent(inout)::prefix'//nl//'real,intent(inout)::matrix'//nl//'dimension prefix(0:nx), & ! same statement'//nl// &
        '   matrix(2,*)'//nl// &
        'prefix(2)=prefix(2)+1'//nl//'matrix(1,2)=matrix(1,2)+2'//nl// &
        'end subroutine'//nl//'end module'//nl//'program demo'//nl//'use m, only:update'//nl// &
        'implicit none'//nl//'real::bank(-2:5)'//nl//'bank=[1.,2.,3.,4.,5.,6.,7.,8.]'//nl// &
        'call update(nx=2,nn=2,prefix=bank(-2),matrix=bank(2))'//nl// &
        "write(*,'(8f5.1)')bank"//nl//'end program'
    type(program_t)::p,bad
    type(diagnostic_t)::d
    integer::j,trial,prefix,matrix,alternative,upper,anchor
    trial=0
    call parse_subset(source,p,d)
    call expect(d%code==0,'parse ordered multi-entity standalone DIMENSION')
    call verify_frontend(source,p,d)
    call expect(d%code==0,'attest standalone array bounds and separate scalar type declarations')
    prefix=0;matrix=0;alternative=0
    do j=1,p%ns
        if(p%symbols(j)%name=='prefix')prefix=j
        if(p%symbols(j)%name=='matrix')matrix=j
        if(p%symbols(j)%name=='nn')alternative=j
    end do
    call expect(min(prefix,matrix,alternative)>0,'symbols found')
    upper=p%symbols(prefix)%upper_expr
    anchor=p%symbols(matrix)%upper_expr
    call expect(valid_standalone_dimension_metadata(p),'canonical standalone DIMENSION metadata')
    do trial=1,8
        bad=p
        select case(trial)
        case(1)
            bad%symbols(matrix)%dimension_column=bad%symbols(matrix)%dimension_column+1
        case(2)
            bad%symbols(prefix)%dimension_line=0
            bad%symbols(prefix)%dimension_column=0
        case(3)
            bad%expressions(upper)%symbol=alternative
        case(4)
            bad%expressions(upper)%column=bad%expressions(upper)%column+1
        case(5)
            bad%symbols(matrix)%line=bad%symbols(matrix)%dimension_line
            bad%symbols(matrix)%column=bad%symbols(matrix)%dimension_column
        case(6)
            bad%symbols(matrix)%upper_bound2=1
        case(7)
            bad%expressions(anchor)%column=bad%expressions(anchor)%column+1
        case(8)
            bad%symbols(prefix)%dummy_intent=1
        end select
        if(trial<=4.or.trial==7)call expect(valid_standalone_dimension_metadata(bad), &
            'mutation still passes structural metadata proof')
        d=diagnostic_t()
        call verify_frontend(source,bad,d)
        call expect(d%code/=0,'reject forged entity, removed slot, changed binding/role or shifted source bound')
    end do
    print '(a)','PASS: eight standalone DIMENSION source mutations'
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
