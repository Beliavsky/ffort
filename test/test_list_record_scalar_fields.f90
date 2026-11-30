! SPDX-License-Identifier: MIT
program test_list_record_scalar_fields
    use, intrinsic :: iso_fortran_env, only: int64
    use fi_ir
    use fi_parser, only: parse_subset
    use fi_frontend, only: verify_frontend
    use fi_runtime, only: execute_program, input_unit_t
    implicit none
    character(*),parameter::nl=new_line('a')
    character(*),parameter::source='module m'//nl//'implicit none'//nl// &
        'type :: entry_t'//nl//'integer :: key=3, sibling=8'//nl//'real(8) :: gain=-2.0_8'//nl// &
        'end type'//nl//'end module'//nl//'program p'//nl//'use m'//nl//'implicit none'//nl// &
        'integer, parameter :: iu=20'//nl//'integer :: ios'//nl// &
        'type(entry_t) :: payload'//nl//'type(entry_t) :: alternate'//nl// &
        'read(unit=iu,fmt=*,iostat=ios) payload%key, &'//nl//'    payload%gain'//nl// &
        'if(ios/=0.or.payload%key/=23.or.payload%gain/=4.5_8) error stop 1'//nl// &
        'if(payload%sibling/=8.or.alternate%key/=3) error stop 2'//nl//'end program'
    type(program_t)::p,bad
    type(diagnostic_t)::d
    type(input_unit_t)::inputs(1)
    integer::trial,k,pc,field1,field2,base1,base2,owner,alternate,stat
    trial=0
    call parse_subset(source,p,d)
    call expect(d%code==0,'source parses')
    call verify_frontend(source,p,d)
    call expect(d%code==0,'source validates')
    inputs(1)=input_unit_t(unit=20,data='23 4.5'//nl)
    call execute_program(p,d,input_units=inputs,max_steps=10000_int64)
    call expect(d%code==0,'virtual unit sets both fields and keeps distinct siblings unchanged')

    pc=0;alternate=0
    do k=1,p%nc
        if(p%code(k)%op==op_read_external)pc=k
    end do
    do k=1,p%ns
        if(p%symbols(k)%name=='alternate')alternate=k
    end do
    call expect(min(pc,alternate)>0,'locate source READ and alternate record')
    call expect(valid_external_record_field_read(p,p%code(pc)),'canonical field-list proof')
    field1=p%code(pc)%items(1);field2=p%code(pc)%items(2)
    base1=p%expressions(field1)%left;base2=p%expressions(field2)%left
    owner=p%expressions(base1)%symbol;stat=p%expressions(p%code(pc)%b)%symbol
    do trial=1,16
        bad=p
        select case(trial)
        case(1); bad%expressions(field1)%symbol=17
        case(2); bad%expressions(field2)%typ=ty_integer
        case(3); bad%expressions(field2)%real_kind=4
        case(4); bad%code(pc)%items(2)=field1
        case(5); bad%expressions(base2)%symbol=alternate
        case(6); bad%expressions(base1)%rank=1
        case(7); bad%symbols(owner)%is_target=.true.
        case(8); bad%symbols(owner)%is_dummy=.true.
        case(9); bad%symbols(stat)%is_target=.true.
        case(10); bad%expressions(field1)%left=field1
        case(11); bad%code(pc)%items=[field1]
        case(12); bad%code(pc)%items=[(field1,k=1,17)]
        case(13); bad%expressions(field2)%symbol=0
        case(14); bad%expressions(field1)%symbol=2 ! Valid, same type sibling, not named by the source.
        case(15); bad%code(pc)%items=[field2,field1]
        case(16); bad%expressions(field2)%column=bad%expressions(field2)%column+1
        end select
        if(trial<=13)call expect(.not.valid_external_record_field_read(bad,bad%code(pc)), &
            'IR rejects malformed numeric field list or unsafe authority')
        d=diagnostic_t();call verify_frontend(source,bad,d)
        call expect(d%code/=0,'adapter rejects malformed list or wrong source occurrence')
        if(trial>=14)cycle
        inputs(1)=input_unit_t(unit=20,data='23 4.5'//nl)
        d=diagnostic_t();call execute_program(bad,d,input_units=inputs,max_steps=10000_int64)
        call expect(d%code==2,'runtime independently rejects malformed list')
    end do
    print '(a)','PASS: numeric record fields via virtual READ, 16 source and 13 IR/runtime guards'
contains
    subroutine expect(ok,label)
        logical,intent(in)::ok
        character(*),intent(in)::label
        if(ok)return
        print *,trial,label
        if(allocated(d%message))print *,d%message
        error stop 1
    end subroutine
end program
