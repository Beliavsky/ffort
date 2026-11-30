! SPDX-License-Identifier: MIT
program test_intentless_leading_slot_guards
    use fi_ir
    use fi_parser, only: parse_subset
    use fi_frontend, only: verify_frontend
    use fi_runtime, only: execute_program
    implicit none
    character(*),parameter::nl=new_line('a')
    character(*),parameter::source='module m'//nl//'contains'//nl// &
        'subroutine touch(npt,xpt)'//nl//'implicit real(8)(a-h,o-z)'//nl//'dimension xpt(npt,*)'//nl// &
        'xpt(1,npt+1)=xpt(1,1)+22.0_8'//nl//'end subroutine'//nl//'end module'//nl// &
        'program p'//nl//'use m,only:touch'//nl//'implicit none'//nl// &
        'real(8)::w(-2:3)'//nl//'w=[5.0_8,6.0_8,7.0_8,8.0_8,9.0_8,10.0_8]'//nl// &
        'call touch(1+1,w(-1))'//nl//'if(w(-2)/=5.0_8.or.w(3)/=28.0_8) error stop 4'//nl//'end'
    type(program_t)::p,bad
    type(diagnostic_t)::d
    integer::pc,f,s,j,n,store,module_id
    pc=0;store=0
    call parse_subset(source,p,d)
    call expect(d%code==0,'parse a source-derived default INTEGER leading dummy')
    call verify_frontend(source,p,d)
    call expect(d%code==0,'attest the exact source leading bound and actual slot')
    call execute_program(p,d)
    call expect(d%code==0,'valid partial-capacity store and frozen lead')
    do j=1,p%nc
        if(p%code(j)%op==op_call)pc=j
        if(p%code(j)%scope>0.and.p%code(j)%op==op_assign)store=j
    end do
    call expect(pc>0.and.store>0,'matrix CALL and leaf store found')
    f=p%code(pc)%symbol;s=p%procedures(f)%args(1);module_id=p%procedures(f)%module_id
    call expect(p%symbols(s)%dummy_intent==0.and.p%symbols(s)%intentless_lead_implicit,'source INTENT stays absent')
    call expect(valid_intentless_lead(p,s).and.assumed_size_data_intent(p%symbols(s))==1,'leading read-only proof')
    do n=1,4
        bad=p
        select case(n)
        case(1)
            bad%symbols(s)%intentless_lead=.false.
        case(2)
            bad%symbols(s)%dummy_intent=3
        case(3)
            bad%module_implicit_none(module_id)=.true.
        case(4)
            bad%code(store)%symbol=s
            bad%code(store)%b=0;bad%code(store)%d=0
        end select
        call expect(.not.valid_intentless_vectors(bad),'forged leader metadata or possible store rejected')
        d=diagnostic_t()
        call execute_program(bad,d)
        call expect(d%code/=0,'runtime rejects the mutated IR')
    end do
    print '(a)','PASS: implicit leading bound and four forged read-only proof guards'
contains
    subroutine expect(ok,what)
        logical,intent(in)::ok
        character(*),intent(in)::what
        if(ok)return
        print '(a)',what
        if(allocated(d%message))print '(a)',d%message
        error stop 1
    end subroutine
end program
