! SPDX-License-Identifier: MIT
program test_public_procedure_export_guards
    use fi_ir, only: program_t,diagnostic_t,valid_use_renames,direct_public_procedure_origin, &
        public_procedure_export,procedure_facade_visible
    use fi_parser, only: parse_subset
    use fi_frontend, only: verify_frontend
    implicit none
    character,parameter::nl=achar(10)
    character(*),parameter::source= &
        'module origin'//nl// &
        'implicit none'//nl// &
        'private'//nl// &
        'public :: advance_value'//nl// &
        'contains'//nl// &
        'integer function advance_value(i) result(j)'//nl// &
        'integer,intent(in)::i'//nl// &
        'j=i+3'//nl// &
        'end function'//nl// &
        'end module'//nl// &
        'module facade'//nl// &
        'use origin, only:advance_value'//nl// &
        'implicit none'//nl// &
        'public :: advance_value'//nl// &
        'end module'//nl// &
        'program main'//nl// &
        'use facade, only:advance_value'//nl// &
        'use origin, only:advance_value'//nl// &
        'implicit none'//nl// &
        'print *,advance_value(4)'//nl// &
        'end program'//nl
    type(program_t)::p,q
    type(diagnostic_t)::d
    integer::f

    call parse_subset(source,p,d)
    call expect(d%code==0,'parse')
    call verify_frontend(source,p,d)
    call expect(d%code==0,'independent source')
    f=public_procedure_export(p,2,'advance_value')
    call expect(f/=0.and.p%np==1,'only canonical original procedure retained')
    call expect(direct_public_procedure_origin(p,2,'advance_value')==f,'exact provider')
    call expect(procedure_facade_visible(p,f,0),'combined direct and facade scope is unambiguous')

    q=p
    q%procedures(f)%is_public=.false.
    call expect(.not.valid_use_renames(q),'reject forged private origin')

    q=p
    q%use_only(1)=.false.
    call expect(.not.valid_use_renames(q),'reject forged wildcard provider')

    q=p
    q%public_procedure_targets(2,2)=f
    q%n_public_procedure_targets(2)=2
    call expect(.not.valid_use_renames(q),'reject duplicate procedure export cell')

    q=p
    q%public_procedure_targets(1,2)=9999
    call expect(.not.valid_use_renames(q),'reject out-of-range procedure export target')

    q=p
    q%n_public_procedure_targets(2)=0
    q%public_procedure_targets(1,2)=0
    call expect(valid_use_renames(q),'omitted export is otherwise well formed as IR')
    call verify_frontend(source,q,d)
    call expect(d%code/=0,'source gate rejects erased explicit PUBLIC edge')

    print '(a)', 'PASS: one-hop public procedure export and five guards'
contains
    subroutine expect(ok,message)
        logical,intent(in)::ok
        character(*),intent(in)::message
        if(ok)return
        print '(a)',message
        if(allocated(d%message))print '(a)',d%message
        error stop 1
    end subroutine
end program
