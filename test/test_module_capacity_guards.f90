! SPDX-License-Identifier: MIT
program test_module_capacity_guards
    use, intrinsic :: iso_fortran_env, only: int64, error_unit
    use fi_ir
    use fi_parser, only: parse_subset
    use fi_frontend, only: verify_frontend
    use fi_runtime, only: execute_program
    implicit none
    character(*),parameter::nl=new_line('a')
    character(:),allocatable::source
    character(3)::name
    character(4)::digits
    type(program_t)::p,bad
    type(diagnostic_t)::d
    integer::j,k,q
    j=0;source=''
    do k=1,23
        write(name,'("m",i2.2)')k
        write(digits,'(i0)')k
        source=source//'module '//name//nl//'implicit none'//nl//'private'//nl// &
            'integer,parameter,public:: v'//name(2:)//'='//trim(digits)//nl//'end module '//name//nl
    end do
    source=source//'module m24'//nl//'use m23,only:q=>v23'//nl//'use m22,only:v22'//nl// &
        'implicit none'//nl//'private'//nl//'public:: total,v22'//nl// &
        'contains'//nl//'integer function total(i)'//nl//'integer,intent(in)::i'//nl// &
        'total=q+v22+i'//nl//'end function'//nl//'end module'//nl// &
        'program probe'//nl//'use m24,only:total,v22'//nl//'use m23,only:qmain=>v23'//nl// &
        'implicit none'//nl//'if(total(1)/=46.or.qmain/=23.or.v22/=22)error stop 1'//nl//'end program'
    call parse_subset(source,p,d)
    call expect(d%code==0,'parser accepts exactly 24 module definitions')
    call verify_frontend(source,p,d)
    call expect(d%code==0,'producer agrees on high-id labels, ONLY, renames and export')
    call expect(max_modules==24.and.p%nm==24.and.p%nu==4,'module and import counts')
    call expect(size(p%uses)==136.and.size(p%only_names,2)==136,'independent USE capacity is unchanged')
    call expect(p%use_scopes(1)==-24.and.p%uses(1)==23,'distinct from unknown scope sentinel')
    call expect(allocated(p%only_rename_symbols).and.allocated(p%public_parameter_symbols),'rename and export banks')
    q=p%only_rename_symbols(1,1)
    call expect(q>=1.and.q<=p%ns,'rename identifies a real symbol')
    call expect(p%symbols(q)%scope==-23.and.p%symbols(q)%name=='v23','rename reaches true origin')
    call expect(p%n_public_parameter_symbols(24)==1,'public parameter exported through module 24')
    call execute_program(p,d,max_steps=20000_int64)
    call expect(d%code==0,'only fabricated source evaluates in native check')
    do j=1,10
        bad=p
        select case(j)
        case(1);bad%nm=25
        case(2);bad%use_scopes(1)=-25
        case(3);bad%use_scopes(1)=-17
        case(4);bad%uses(1)=25
        case(5);bad%uses(1)=24
        case(6);bad%only_rename_symbols(1,1)=p%ns+1
        case(7);bad%nu=137
        case(8);bad%n_public_parameter_symbols(24)=2
        case(9);bad%only_rename_symbols(1,p%nu+1)=q
        case(10);bad%symbols(q)%is_public=.false.
        end select
        d=diagnostic_t()
        call verify_frontend(source,bad,d)
        call expect(d%code/=0,'independent producer rejects invalid count, scope, owner or identity')
        d=diagnostic_t()
        call execute_program(bad,d,max_steps=20000_int64)
        call expect(d%code==2,'runtime ingress rejects malformed module metadata')
    end do
    print '(a)','PASS: 24 high-id modules, 136 USE capacity, ten source and runtime metadata guards'
contains
    subroutine expect(passed,reason)
        logical,intent(in)::passed
        character(*),intent(in)::reason
        if(passed)return
        write(error_unit,'(i0,2a)')j,': ',reason
        if(allocated(d%message))write(error_unit,'(a)')d%message
        stop 1
    end subroutine
end program
