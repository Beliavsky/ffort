! SPDX-License-Identifier: MIT
program test_internal_allocatable_out_read_guards
    use, intrinsic :: iso_fortran_env, only: int64
    use fi_ir
    use fi_parser, only: parse_subset
    use fi_frontend, only: verify_frontend
    use fi_runtime, only: execute_program
    implicit none
    character(*),parameter::nl=new_line('a')
    character(*),parameter::source='module m'//nl//'implicit none'//nl//'contains'//nl// &
        'subroutine fill(xx)'//nl//'real(8),allocatable,intent(out) :: xx(:,:)'//nl// &
        'character(5),allocatable :: labels(:), alternate(:)'//nl// &
        'character(32) :: line, twin'//nl//'integer :: i,j,ios,other'//nl// &
        'allocate(labels(-1:0),alternate(-1:0),xx(3:4,-2:-1))'//nl// &
        'labels="old";alternate="old";xx=9.0_8;i=3;j=3;ios=0;other=0'//nl// &
        'line="apple pear 1.25 2.5";twin=line'//nl// &
        'read(unit=line,fmt=*,iostat=ios) labels, &'//nl//'   xx(i,:)'//nl// &
        'if(ios/=0.or.labels(-1)/="apple".or.labels(0)/="pear") error stop 1'//nl// &
        'end subroutine'//nl//'end module'//nl//'program p'//nl//'use m'//nl//'implicit none'//nl// &
        'real(8),allocatable :: outvals(:,:)'//nl//'call fill(outvals)'//nl// &
        'if(outvals(3,-2)/=1.25_8.or.outvals(3,-1)/=2.5_8.or.outvals(4,-2)/=9.0_8) error stop 2'//nl// &
        'end program'
    type(program_t)::p,bad
    type(diagnostic_t)::d
    integer::trial,k,pc,letters,row,idx,twin,other,alternate,j
    trial=0
    call parse_subset(source,p,d)
    call expect(d%code==0,'parse closed mixed-list shape')
    call verify_frontend(source,p,d)
    call expect(d%code==0,'prove exact two destination spans, controls, and row colon')
    call execute_program(p,d,max_steps=500000_int64)
    call expect(d%code==0,'runtime fills both targets and preserves other rows')
    pc=0;twin=0;other=0;alternate=0;j=0
    do k=1,p%nc
        if(p%code(k)%op==op_read_internal)pc=k
    end do
    do k=1,p%ns
        select case(p%symbols(k)%name)
        case('twin');twin=k
        case('other');other=k
        case('alternate');alternate=k
        case('j');j=k
        end select
    end do
    call expect(min(pc,twin,other,alternate,j)>0,'locate controls and targets')
    letters=p%code(pc)%items(1);row=p%code(pc)%items(2);idx=p%expressions(row)%left
    call expect(idx>0.and.valid_internal_allocatable_out_mixed_read(p,p%code(pc)),'canonical shared recognition')
    do trial=1,15
        bad=p
        select case(trial)
        case(1); bad%code(pc)%items=[row,letters]
        case(2); bad%code(pc)%items=[letters,letters]
        case(3); bad%code(pc)%items(1)=p%ne+1
        case(4); bad%expressions(row)%rank=0
        case(5); bad%expressions(row)%triplet(2)=.false.
        case(6); bad%expressions(idx)%typ=ty_real
        case(7); bad%expressions(idx)%scope=0
        case(8); bad%expressions(row)%left2=idx
        case(9); bad%code(pc)%b=p%ne+1
        case(10); bad%code(pc)%a=0
        case(11); bad%expressions(p%code(pc)%a)%symbol=twin
        case(12); bad%expressions(p%code(pc)%b)%symbol=other
        case(13); bad%expressions(letters)%symbol=alternate
        case(14); bad%expressions(idx)%symbol=j
        case(15); bad%expressions(row)%column=bad%expressions(row)%column+1
        end select
        if(trial<=10)call expect(.not.valid_internal_allocatable_out_mixed_read(bad,bad%code(pc)), &
            'shared proof rejects malformed controls or target descriptors')
        d=diagnostic_t();call verify_frontend(source,bad,d)
        call expect(d%code/=0,'independent source proof rejects malformed or displaced source metadata')
        if(trial>10)cycle
        d=diagnostic_t();call execute_program(bad,d,max_steps=500000_int64)
        call expect(d%code==2,'runtime rejects malformed mixed read metadata before store')
    end do
    print '(a)','PASS: mixed internal READ, 15 adapter and 10 shared/runtime guards'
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
