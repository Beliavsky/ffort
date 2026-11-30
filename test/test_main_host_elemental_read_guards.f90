! SPDX-License-Identifier: MIT
program test_main_host_elemental_read_guards
    use fi_ir
    use fi_parser, only: parse_subset
    use fi_frontend, only: verify_frontend
    use fi_runtime, only: execute_program
    implicit none
    character(*),parameter::nl=new_line('a'),source= &
        'program model'//nl//'implicit none'//nl//'real::ymm,res'//nl//'ymm=3.0'//nl// &
        'res=ff(2.0)'//nl//'if(res/=6.0)error stop 4'//nl// &
        'ymm=9.0'//nl//'res=ff(3.0)'//nl//'if(res/=27.0)error stop 5'//nl// &
        'contains'//nl//'elemental real function ff(x) result(v)'//nl// &
        'real,intent(in)::x'//nl//'v=ymm*x'//nl//'end function'//nl//'end program'
    type(program_t)::p,bad
    type(diagnostic_t)::d
    integer::cl,host,j,reference,assignment,m,checks
    checks=0;m=0;reference=0;assignment=0
    call parse_subset(source,p,d)
    call expect(d%code==0,'parse')
    call verify_frontend(source,p,d)
    call expect(d%code==0,'source verify')
    call execute_program(p,d)
    call expect(d%code==0,'execute snapshots from distinct MAIN states')
    do j=1,p%ns
        if(p%symbols(j)%name=='ymm')host=j
    end do
    cl=1
    do j=1,p%ne
        if(p%expressions(j)%scope==cl.and.p%expressions(j)%symbol==host.and. &
           p%expressions(j)%kind==ex_variable)reference=j
    end do
    do j=1,p%nc
        if(p%code(j)%scope==cl.and.p%code(j)%op==op_assign)assignment=j
    end do
    call expect(reference>0.and.assignment>0,'bind independent mutators')
    call expect(valid_main_host_elemental_real_reference(p,p%expressions(reference)),'valid shared proof')
    do m=1,17
        bad=p
        select case(m)
        case(1)
            bad%symbols(host)%is_target=.true.
        case(2)
            bad%symbols(host)%is_pointer=.true.
        case(3)
            bad%symbols(host)%is_allocatable=.true.
        case(4)
            bad%symbols(host)%is_saved=.true.
        case(5)
            bad%symbols(host)%scope=cl
            call expect(.not.valid_main_host_elemental_real_reference(bad,bad%expressions(reference)), &
                'invented local declaration invalidates capture proof')
            d=diagnostic_t()
            call verify_frontend(source,bad,d)
            call expect(d%code/=0,'source rejects invented scope')
            cycle
        case(6)
            bad%symbols(host)%real_kind=8
        case(7)
            bad%expressions(reference)%real_kind=8
        case(8)
            bad%expressions(reference)%rank=1
        case(9)
            bad%expressions(reference)%left=1
        case(10)
            bad%expressions(reference)%op='x'
        case(11)
            bad%procedures(cl)%main_host=.false.
        case(12)
            bad%procedures(cl)%is_recursive=.true.
        case(13)
            bad%procedures(cl)%is_simple=.true.
        case(14)
            bad%procedures(cl)%is_pure=.false.
        case(15)
            bad%expressions(reference)%scope=0
        case(16)
            bad%code(assignment)%symbol=host
            d=diagnostic_t()
            call verify_frontend(source,bad,d)
            call expect(d%code/=0,'adapter rejects forged host write')
            d=diagnostic_t()
            call execute_program(bad,d)
            call expect(d%code/=0,'runtime rejects forged host write')
            call expect(index(d%message,'snapshot is read only')>0,'specific writable snapshot fence')
            cycle
        case(17)
            bad%expressions(reference)%column=bad%expressions(reference)%column+1
            call expect(valid_main_host_elemental_real_reference(bad,bad%expressions(reference)), &
                'shape-only proof cannot independently prove source coordinates')
            d=diagnostic_t()
            call verify_frontend(source,bad,d)
            call expect(d%code/=0,'adapter independently rejects wrong occurrence')
            cycle
        end select
        call expect(.not.valid_main_host_elemental_real_reference(bad,bad%expressions(reference)), &
                    'shared proof rejects malformed capture')
        d=diagnostic_t()
        call verify_frontend(source,bad,d)
        call expect(d%code/=0,'producer rejects malformed capture')
        d=diagnostic_t()
        call execute_program(bad,d)
        call expect(d%code/=0,'runtime rejects malformed capture')
    end do
    print '(a,i0)','PASS: checked MAIN-host ELEMENTAL scalar snapshot guards: ',checks
contains
    subroutine expect(ok,label)
        logical,intent(in)::ok
        character(*),intent(in)::label
        checks=checks+1
        if(ok)return
        print *,trim(label),' mutation ',m
        if(allocated(d%message))print *,d%message
        error stop 1
    end subroutine
end program
