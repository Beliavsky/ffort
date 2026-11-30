! SPDX-License-Identifier: MIT
program test_virtual_readwrite_source_guards
    use, intrinsic :: iso_fortran_env, only: error_unit
    use fi_ir
    use fi_parser, only: parse_subset
    use fi_frontend, only: verify_frontend
    implicit none
    character(*),parameter::nl=new_line('a')
    character(*),parameter::source='module helpers'//nl// &
        'implicit none'//nl//'contains'//nl// &
        'subroutine connect(iu,filename,action_name)'//nl// &
        'integer,intent(in)::iu'//nl// &
        'character(*),intent(in)::filename,action_name'//nl// &
        'integer::rc,other_rc,other_unit'//nl// &
        'character(8)::other_file'//nl// &
        'other_unit=11'//nl//'other_file="book.dat"'//nl// &
        'select case(action_name)'//nl// &
        'case("rw")'//nl// &
        'open(file=filename,status="RePlAcE  ",action="READWRITE",unit=iu,iostat=rc)'//nl// &
        'if(rc/=0)error stop 1'//nl// &
        'case default'//nl//'error stop 2'//nl//'end select'//nl// &
        'end subroutine'//nl//'end module'//nl// &
        'program p'//nl//'use helpers,only:connect'//nl//'implicit none'//nl// &
        'call connect(10,"book.dat","rw")'//nl//'end program'
    type(program_t)::p,bad
    type(diagnostic_t)::d
    integer::i,j,pc,unit,file,action,status,ios,alt_file,alt_unit,alt_status
    i=0;pc=0;alt_file=0;alt_unit=0;alt_status=0
    call parse_subset(source,p,d)
    call expect(d%code==0,'original parser')
    call verify_frontend(source,p,d)
    call expect(d%code==0,'original independent source')
    do j=1,p%nc
        if(valid_virtual_readwrite_replace(p,p%code(j)))pc=j
    end do
    do j=1,p%ns
        select case(p%symbols(j)%name)
        case('other_file');alt_file=j
        case('other_unit');alt_unit=j
        case('other_rc');alt_status=j
        end select
    end do
    call expect(pc>0.and.alt_file>0.and.alt_unit>0.and.alt_status>0,'source identities')
    unit=p%code(pc)%a;file=p%code(pc)%b;ios=p%code(pc)%c
    action=p%code(pc)%items(1);status=p%code(pc)%items(2)
    do i=1,7
        bad=p
        select case(i)
        case(1);bad%expressions(unit)%symbol=alt_unit
        case(2)
            bad%expressions(file)%symbol=alt_file
            bad%expressions(file)%character_len=p%symbols(alt_file)%character_len
        case(3);bad%expressions(ios)%symbol=alt_status
        case(4);bad%expressions(action)%value%s='readwrite'
        case(5);bad%expressions(status)%value%s='replace  '
        case(6);bad%expressions(file)%column=bad%expressions(file)%column+3
        case(7);bad%expressions(action)%column=bad%expressions(action)%column+1
        end select
        call expect(valid_virtual_readwrite_replace(bad,bad%code(pc)),'alternate structurally valid')
        d=diagnostic_t()
        call verify_frontend(source,bad,d)
        call expect(d%code/=0,'alternate source identity denied')
    end do
    print '(a)','PASS: seven independent READWRITE REPLACE source mutations'
contains
    subroutine expect(ok,description)
        logical,intent(in)::ok
        character(*),intent(in)::description
        if(ok)return
        write(error_unit,'(a,i0,2a)') 'case ',i,': ',description
        if(allocated(d%message))write(error_unit,'(a)')d%message
        stop 1
    end subroutine
end program
