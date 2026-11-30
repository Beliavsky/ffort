! SPDX-License-Identifier: MIT
program test_standalone_external_guards
    use fi_ir
    use fi_parser, only: parse_subset
    use fi_frontend, only: verify_frontend
    use fi_runtime, only: execute_program
    implicit none
    type(diagnostic_t)::d
    type(program_t)::p
    integer::i,j,q,pc,dst,checks
    character(*),parameter::nl=new_line('a')
    character(*),parameter::source='program main'//nl//'implicit none'//nl//'integer::a,b'//nl// &
        'a=7'//nl//'call runit(a,b)'//nl//'if(b/=8) error stop'//nl//'end program main'//nl// &
        'subroutine runit(a,b)'//nl//'implicit none'//nl//'integer,intent(in)::a'//nl// &
        'integer,intent(out)::b'//nl//'b=a+1'//nl//'end subroutine runit'
    checks=0
    do i=0,9
        call parse_subset(source,p,d)
        call expect(d%code==0,'parse standalone external')
        q=0;pc=0
        do j=1,p%np
            if(standalone_external_subroutine(p%procedures(j)))q=j
        end do
        do j=1,p%nc
            if(p%code(j)%op==op_call.and.p%code(j)%symbol==q)pc=j
        end do
        call expect(q>0.and.pc>0,'external indices')
        dst=p%procedures(q)%args(2)
        select case(i)
        case(1);p%procedures(q)%module_name=''
        case(2);p%procedures(q)%module_id=1
        case(3);p%procedures(q)%main_host=.true.
        case(4);p%procedures(q)%is_public=.true.
        case(5);p%procedures(q)%parent_procedure=q
        case(6);p%symbols(dst)%is_optional=.true.
        case(7);p%code(pc)%items(2)=p%code(pc)%items(1)
        case(8);p%code(pc)%bound_binding=1
        case(9);p%procedures(q)%args(2)=p%procedures(q)%args(1)
        end select
        call verify_frontend(source,p,d)
        call expect((d%code==0).eqv.(i==0),'independent source proof')
        d=diagnostic_t()
        call execute_program(p,d)
        call expect((d%code==0).eqv.(i==0),'runtime ingress/call')
    end do
    print *, 'PASS: standalone external checks:',checks
contains
    subroutine expect(ok,label)
        logical,intent(in)::ok
        character(*),intent(in)::label
        checks=checks+1
        if(ok)return
        print *,i,label
        if(allocated(d%message))print *,d%message
        error stop 'standalone external validation failure'
    end subroutine
end program

