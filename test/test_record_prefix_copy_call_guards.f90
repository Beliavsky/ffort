! SPDX-License-Identifier: MIT
program test_record_prefix_copy_call_guards
    use fi_ir
    use fi_parser, only: parse_subset
    use fi_frontend, only: verify_frontend
    implicit none
    character(*),parameter::nl=new_line('a')
    character(*),parameter::source= &
        'module prefix_call_reference'//nl// &
        '  implicit none'//nl// &
        '  type :: sample_cell'//nl// &
        '    integer :: key=0, serial=0'//nl// &
        '  end type'//nl// &
        '  type :: other_cell'//nl// &
        '    integer :: stamp=0'//nl// &
        '  end type'//nl// &
        '  interface set_alloc'//nl// &
        '    module procedure assign_samples, assign_other'//nl// &
        '  end interface'//nl// &
        'contains'//nl// &
        '  subroutine assign_samples(source,created)'//nl// &
        '    type(sample_cell),intent(in) :: source(-7:)'//nl// &
        '    type(sample_cell),allocatable,intent(out) :: created(:)'//nl// &
        '    allocate(created(size(source)))'//nl// &
        '    created=source'//nl// &
        '  end subroutine'//nl// &
        '  subroutine assign_other(source,created)'//nl// &
        '    type(other_cell),intent(in) :: source(:)'//nl// &
        '    type(other_cell),allocatable,intent(out) :: created(:)'//nl// &
        '    allocate(created(size(source)))'//nl// &
        '    created=source'//nl// &
        '  end subroutine'//nl// &
        '  subroutine crop(source,n,created)'//nl// &
        '    type(sample_cell),intent(in) :: source(-3:)'//nl// &
        '    integer,intent(in) :: n'//nl// &
        '    type(sample_cell),allocatable,intent(out) :: created(:)'//nl// &
        '    integer,allocatable :: ipos(:)'//nl// &
        '    allocate(ipos(5))'//nl// &
        '    ipos=-844'//nl// &
        '    ipos(1)=-1'//nl// &
        '    ipos(2)=-3'//nl// &
        '    ipos(3)=-1'//nl// &
        '    ipos(4)=-2'//nl// &
        '    call set_alloc(source(ipos(:n)),created)'//nl// &
        '  end subroutine'//nl// &
        'end module'//nl// &
        'program verify_prefix_call'//nl// &
        '  use prefix_call_reference,only:sample_cell,crop'//nl// &
        '  implicit none'//nl// &
        '  type(sample_cell),allocatable :: source(:),selected(:)'//nl// &
        '  integer :: i'//nl// &
        '  allocate(source(8:10),selected(-4:-2))'//nl// &
        '  source(8)%key=11'//nl// &
        '  source(8)%serial=91'//nl// &
        '  source(9)%key=11'//nl// &
        '  source(9)%serial=82'//nl// &
        '  source(10)%key=22'//nl// &
        '  source(10)%serial=73'//nl// &
        '  call crop(source,4,selected)'//nl// &
        '  write(*,''(2(i0,1x))'') lbound(selected,1),size(selected)'//nl// &
        '  do i=1,size(selected)'//nl// &
        '    write(*,''(2(i0,1x))'') selected(i)%key,selected(i)%serial'//nl// &
        '  end do'//nl// &
        '  selected(1)%serial=-100'//nl// &
        '  write(*,''(2(i0,1x))'') source(10)%serial,selected(3)%serial'//nl// &
        '  call crop(source,0,selected)'//nl// &
        '  write(*,''(l1,1x,i0)'') allocated(selected),size(selected)'//nl// &
        '  call crop(source,2,selected)'//nl// &
        '  write(*,''(2(i0,1x))'') selected(1)%serial,selected(2)%serial'//nl// &
        'end program'//nl
    type(program_t)::good,bad
    type(diagnostic_t)::d
    integer::pc,x,y,r,q,checks
    checks=0
    call parse_subset(source,good,d)
    call expect(d%code==0)
    call verify_frontend(source,good,d)
    call expect(d%code==0)
    do pc=1,good%nc
        if(valid_record_prefix_copy_call(good,good%code(pc)))exit
    end do
    call expect(pc<=good%nc)
    x=good%code(pc)%items(1)
    y=good%code(pc)%items(2)
    r=good%expressions(x)%left
    q=good%code(pc)%symbol
    bad=good
    bad%code(pc)%items(2)=x
    call reject()
    bad=good
    bad%expressions(y)%symbol=good%expressions(x)%symbol
    call reject()
    bad=good
    bad%expressions(r)%triplet(2)=.true.
    call reject()
    bad=good
    bad%procedures(q)%first=bad%procedures(q)%first+1
    call reject()
    bad=good
    bad%code(pc)%generic_id=good%ng+1
    call reject()
    bad=good
    bad%expressions(x)%scope=0
    call reject()
    write(*,'(a,i0)') 'PASS selected record prefix copy guards: ',checks
contains
    subroutine expect(ok)
        logical,intent(in)::ok
        if(.not.ok)then
            write(*,'(a,i0)') 'Failed selected record prefix copy guard: ',checks+1
            error stop 1
        end if
        checks=checks+1
    end subroutine
    subroutine reject()
        call expect(.not.valid_record_prefix_copy_call(bad,bad%code(pc)))
        call verify_frontend(source,bad,d)
        call expect(d%code/=0)
    end subroutine
end program
