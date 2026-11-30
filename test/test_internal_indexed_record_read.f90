! SPDX-License-Identifier: MIT
program test_internal_indexed_record_read
    use, intrinsic :: iso_fortran_env, only: int64
    use fi_ir
    use fi_parser, only: parse_subset
    use fi_frontend, only: verify_frontend
    use fi_runtime, only: execute_program
    implicit none

    character(*), parameter :: nl=new_line('a')
    character(*), parameter :: source='module values'//nl// &
        'type :: row'//nl//'character(4) :: w'//nl//'integer :: id'//nl// &
        'real(8) :: value'//nl//'end type'//nl//'end module'//nl// &
        'program demo'//nl//'use values'//nl//'implicit none'//nl// &
        'type(row),allocatable :: rows(:),other(:)'//nl//'character(20) :: text'//nl// &
        'integer :: i,j,ios'//nl//'allocate(rows(-1:1),other(-1:1))'//nl// &
        'i=0'//nl//'j=0'//nl//"text='good,7,5.0'"//nl// &
        'read(text,*,iostat=ios) rows(i)%w,rows(i)%id, &'//nl// &
        '    rows(i)%value'//nl// &
        "if (ios/=0.or.rows(0)%w/='good'.or.rows(0)%id/=7.or.rows(0)%value/=5.0_8) error stop 1"//nl// &
        'end program'
    type(program_t)::base,bad
    type(diagnostic_t)::d
    integer::pc,j,i,trial,r,b,ix,s,other,other_index,stat

    trial=0
    call parse_subset(source,base,d)
    call expect(d%code==0,'parse source')
    call verify_frontend(source,base,d)
    call expect(d%code==0,'verify source')
    call execute_program(base,d,max_steps=10000_int64)
    call expect(d%code==0,'execute source')
    pc=0;other=0;other_index=0
    do i=1,base%nc
        if(base%code(i)%op==op_read_internal)pc=i
    end do
    do i=1,base%ns
        if(base%symbols(i)%name=='other')other=i
        if(base%symbols(i)%name=='j')other_index=i
    end do
    call expect(min(pc,other,other_index)>0,'proof paths exist')
    call expect(valid_internal_indexed_record_read(base,base%code(pc)),'canonical READ')
    r=base%code(pc)%items(1);b=base%expressions(r)%left
    ix=base%expressions(b)%left;s=base%expressions(b)%symbol
    stat=base%expressions(base%code(pc)%b)%symbol

    do trial=1,20
        bad=base
        select case(trial)
        case(1); bad%expressions(r)%column=bad%expressions(r)%column+1
        case(2); bad%expressions(ix)%line=bad%expressions(ix)%line+1
        case(3); bad%expressions(b)%column=bad%expressions(b)%column+1
        case(4); bad%expressions(base%code(pc)%b)%column=bad%expressions(base%code(pc)%b)%column+1
        case(5)
            ! Same owner/type/value, but different ordinal destinations.
            bad%code(pc)%items=[base%code(pc)%items(2),r,base%code(pc)%items(3)]
        case(6); bad%code(pc)%items(2)=r
        case(7); bad%expressions(r)%symbol=17
        case(8); bad%expressions(r)%character_len=3
        case(9); bad%expressions(r)%parenthesized=.true.
        case(10); bad%expressions(b)%symbol=other
        case(11); bad%expressions(ix)%symbol=other_index
        case(12); bad%expressions(ix)%symbol=stat
        case(13); bad%symbols(s)%is_pointer=.true.
        case(14); bad%symbols(s)%is_allocatable=.false.
        case(15); bad%symbols(s)%is_optional=.true.
        case(16); bad%symbols(s)%scope=-1
        case(17); bad%symbols(s)%is_target=.true.
        case(18); bad%expressions(b)%left=r
        case(19); bad%code(pc)%items(1)=base%ne+1
        case(20)
            j=bad%expressions(b)%typ-ty_derived_base
            bad%derived_types(j)%component_allocatable(1)=.true.
        end select
        d=diagnostic_t()
        call verify_frontend(source,bad,d)
        call expect(d%code/=0,'adapter rejects forged READ')
        if(trial<=5)cycle
        call expect(.not.valid_internal_indexed_record_read(bad,bad%code(pc)),'shared proof rejects malformed data')
        d=diagnostic_t()
        call execute_program(bad,d,max_steps=10000_int64)
        call expect(d%code==2,'runtime rejects malformed READ')
    end do
    print '(a)', 'PASS: indexed record-field READ, 20 adapter and 15 runtime mutations'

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
