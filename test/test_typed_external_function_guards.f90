! SPDX-License-Identifier: MIT
program test_typed_external_function_guards
    use fi_ir
    use fi_parser, only: parse_subset
    use fi_frontend, only: verify_frontend
    use fi_runtime, only: execute_program
    implicit none
    character(*),parameter::nl=new_line('a')
    character(*),parameter::source='program main'//nl//'implicit none'//nl// &
        'integer(8),external::wide'//nl//'integer(8)::value'//nl// &
        'value=wide(9007199254740995_8)'//nl//'if(value/=9007199254740999_8) error stop'//nl// &
        'end program main'//nl//'function wide(n) result(ret)'//nl//'implicit none'//nl// &
        'integer(8),intent(in)::n'//nl//'integer(8)::ret'//nl//'ret=n+4_8'//nl//'end function wide'
    type(program_t) :: p
    type(diagnostic_t) :: d
    integer::trial,j,e,f,r,nchecks
    nchecks=0
    do trial=0,8
        call parse_subset(source,p,d)
        call expect(d%code==0,'parse')
        call expect(allocated(p%typed_external_functions),'binding table')
        call expect(size(p%typed_external_functions)==1,'one binding')
        f=p%typed_external_functions(1)%procedure
        r=p%procedures(f)%result_symbol
        e=0
        do j=1,p%ne
            if(p%expressions(j)%kind==ex_user_call.and.p%expressions(j)%symbol==f)e=j
        end do
        call expect(e>0,'canonical expression')
        select case(trial)
        case(1);deallocate(p%typed_external_functions)
        case(2);p%typed_external_functions(1)%procedure=0
        case(3);p%typed_external_functions(1)%kind=4
        case(4);p%symbols(r)%rank=1
        case(5);p%expressions(e)%generic_id=1
        case(6);p%typed_external_functions(1)%column=2
        case(7);p%typed_external_functions=[p%typed_external_functions,p%typed_external_functions]
        case(8);p%procedures(f)%module_name=''
        end select
        call verify_frontend(source,p,d)
        call expect((d%code==0).eqv.(trial==0),'source verification')
        d=diagnostic_t()
        call execute_program(p,d)
        ! Runtime cannot attest the exact source column, only its bounded cache.
        call expect((d%code==0).eqv.(trial==0.or.trial==6),'bounded runtime proof')
    end do
    print *, 'PASS: typed external function checks:',nchecks
contains
    subroutine expect(ok,label)
        logical,intent(in)::ok
        character(*),intent(in)::label
        nchecks=nchecks+1
        if(ok)return
        print *,trial,label
        if(allocated(d%message))print *,d%message
        error stop 'external scalar function proof failed'
    end subroutine
end program
