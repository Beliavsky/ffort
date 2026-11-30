! SPDX-License-Identifier: MIT
program test_main_external_interface_guards
    use fi_ir
    use fi_parser, only: parse_subset
    use fi_frontend, only: verify_frontend
    use fi_runtime, only: execute_program
    implicit none
    type(diagnostic_t)::d
    type(program_t)::p
    integer::trial,f,nchecks
    character(*),parameter::nl=new_line('a')
    character(*),parameter::source='program example'//nl//'implicit none'//nl// &
        'real(8)::buf(-1:0),w'//nl//'interface'//nl//'subroutine objective(q,z)'//nl// &
        'implicit none'//nl//'real(8),intent(in)::q(:)'//nl//'real(8),intent(out)::z'//nl// &
        'end subroutine objective'//nl//'end interface'//nl//'buf=[4.0_8,7.0_8]'//nl// &
        'call objective(buf,w)'//nl//'if(w/=11.0_8) error stop'//nl//'end program example'//nl// &
        'subroutine objective(x,y)'//nl//'implicit none'//nl//'real(8),intent(in)::x(:)'//nl// &
        'real(8),intent(out)::y'//nl//'y=x(1)+x(2)'//nl//'end subroutine objective'
    nchecks=0
    do trial=0,6
        call parse_subset(source,p,d)
        call expect(d%code==0,'parse')
        call expect(allocated(p%main_external_interfaces),'prototype table')
        call expect(size(p%main_external_interfaces)==1,'prototype size')
        f=p%main_external_interfaces(1)%procedure
        call expect(f>0,'bound external target')
        select case(trial)
        case(1);deallocate(p%main_external_interfaces)
        case(2);p%main_external_interfaces(1)%procedure=0
        case(3);p%main_external_interfaces(1)%kind=4
        case(4);p%symbols(p%procedures(f)%args(1))%assumed_shape=.false.
        case(5);p%main_external_interfaces(1)%column=2
        case(6);p%main_external_interfaces=[p%main_external_interfaces,p%main_external_interfaces]
        end select
        call verify_frontend(source,p,d)
        call expect((d%code==0).eqv.(trial==0),'source declaration-to-definition attestation')
        d=diagnostic_t()
        call execute_program(p,d)
        call expect((d%code==0).eqv.(trial==0.or.trial==5),'runtime interface shape and association')
    end do
    print *, 'PASS: MAIN external interface checks:',nchecks
contains
    subroutine expect(ok,label)
        logical,intent(in)::ok
        character(*),intent(in)::label
        nchecks=nchecks+1
        if(ok)return
        print *,trial,label
        if(allocated(d%message))print *,d%message
        error stop 'MAIN explicit external interface validation failed'
    end subroutine
end program
