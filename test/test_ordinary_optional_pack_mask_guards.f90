! SPDX-License-Identifier: MIT
program test_ordinary_optional_pack_mask_guards
    use, intrinsic :: iso_fortran_env, only: int64
    use fi_ir
    use fi_parser, only: parse_subset
    use fi_frontend, only: verify_frontend
    use fi_runtime, only: execute_program
    implicit none
    character(*),parameter::nl=new_line('a')
    character(*),parameter::source= &
        'module computed_pack_check'//nl// &
        '  implicit none'//nl// &
        '  type :: day_cell'//nl// &
        '    integer :: key=0, serial=0'//nl// &
        '  end type'//nl// &
        '  type :: mirror_cell'//nl// &
        '    integer :: key=0, serial=0'//nl// &
        '  end type'//nl// &
        '  interface subset_mask'//nl// &
        '    module procedure make_mask,make_mirror_mask'//nl// &
        '  end interface'//nl// &
        '  interface operator(>=)'//nl// &
        '    module procedure ge_one'//nl// &
        '  end interface'//nl// &
        '  interface operator(<=)'//nl// &
        '    module procedure le_one'//nl// &
        '  end interface'//nl// &
        '  interface set_alloc'//nl// &
        '    module procedure store_pack'//nl// &
        '  end interface'//nl// &
        'contains'//nl// &
        '  elemental logical function ge_one(a,b) result(tf)'//nl// &
        '    type(day_cell),intent(in) :: a,b'//nl// &
        '    tf=a%key>=b%key'//nl// &
        '  end function'//nl// &
        '  elemental logical function le_one(a,b) result(tf)'//nl// &
        '    type(day_cell),intent(in) :: a,b'//nl// &
        '    tf=a%key<=b%key'//nl// &
        '  end function'//nl// &
        '  function make_mask(source,lo,hi) result(mask)'//nl// &
        '    type(day_cell),intent(in) :: source(:)'//nl// &
        '    type(day_cell),intent(in),optional :: lo,hi'//nl// &
        '    logical :: mask(size(source))'//nl// &
        '    mask=.true.'//nl// &
        '    if(present(lo))mask=mask .and. source>=lo'//nl// &
        '    if(present(hi))mask=mask .and. source<=hi'//nl// &
        '  end function'//nl// &
        '  function make_mirror_mask(source,lo,hi) result(mask)'//nl// &
        '    type(mirror_cell),intent(in) :: source(:)'//nl// &
        '    type(mirror_cell),intent(in),optional :: lo,hi'//nl// &
        '    logical :: mask(size(source))'//nl// &
        '    mask=.false.'//nl// &
        '  end function'//nl// &
        '  pure subroutine store_pack(source,filtered)'//nl// &
        '    type(day_cell),intent(in) :: source(:)'//nl// &
        '    type(day_cell),allocatable,intent(out) :: filtered(:)'//nl// &
        '    allocate(filtered(size(source)))'//nl// &
        '    filtered=source'//nl// &
        '  end subroutine'//nl// &
        '  function choose(source,lo,hi) result(filtered)'//nl// &
        '    type(day_cell),intent(in) :: source(:)'//nl// &
        '    type(day_cell),intent(in),optional :: lo,hi'//nl// &
        '    type(day_cell),allocatable :: filtered(:)'//nl// &
        '    call set_alloc(pack(source,subset_mask(source,lo,hi)),filtered)'//nl// &
        '  end function'//nl// &
        '  subroutine show(filtered)'//nl// &
        '    type(day_cell),intent(in) :: filtered(:)'//nl// &
        '    integer :: j,mix'//nl// &
        '    mix=0'//nl// &
        '    do j=1,size(filtered)'//nl// &
        '      mix=10*mix+filtered(j)%serial'//nl// &
        '    end do'//nl// &
        '    write(*,''(2(i0,1x))'') size(filtered),mix'//nl// &
        '  end subroutine'//nl// &
        'end module'//nl// &
        'program verify_pack'//nl// &
        '  use computed_pack_check,only:day_cell,choose,show'//nl// &
        '  implicit none'//nl// &
        '  type(day_cell),allocatable :: bank(:),vacant(:),selected(:)'//nl// &
        '  type(day_cell) :: lo,hi'//nl// &
        '  allocate(bank(-4:0),vacant(0))'//nl// &
        '  bank(-4)%key=4'//nl// &
        '  bank(-4)%serial=1'//nl// &
        '  bank(-3)%key=2'//nl// &
        '  bank(-3)%serial=2'//nl// &
        '  bank(-2)%key=4'//nl// &
        '  bank(-2)%serial=3'//nl// &
        '  bank(-1)%key=7'//nl// &
        '  bank(-1)%serial=4'//nl// &
        '  bank(0)%key=1'//nl// &
        '  bank(0)%serial=5'//nl// &
        '  lo%key=4'//nl// &
        '  hi%key=4'//nl// &
        '  selected=choose(bank)'//nl// &
        '  call show(selected)'//nl// &
        '  selected=choose(bank,lo=lo)'//nl// &
        '  call show(selected)'//nl// &
        '  selected=choose(bank,hi=hi)'//nl// &
        '  call show(selected)'//nl// &
        '  selected=choose(bank,lo,hi)'//nl// &
        '  call show(selected)'//nl// &
        '  hi%key=3'//nl// &
        '  selected=choose(bank,lo,hi)'//nl// &
        '  call show(selected)'//nl// &
        '  selected=choose(vacant)'//nl// &
        '  call show(selected)'//nl// &
        '  write(*,''(l1)'') allocated(selected)'//nl// &
        '  lo%key=1'//nl// &
        '  selected=choose(bank,lo=lo)'//nl// &
        '  call show(selected)'//nl// &
        'end program'//nl
    type(program_t)::good,bad
    type(diagnostic_t)::d
    integer::r,j,checks,a,b
    j=0;checks=0
    call parse_subset(source,good,d)
    call expect(d%code==0)
    call verify_frontend(source,good,d)
    call expect(d%code==0)
    call execute_program(good,d,max_steps=500000_int64)
    call expect(d%code==0)
    do r=1,good%ne
        associate(e=>good%expressions(r))
        if(e%kind/=ex_call.or.e%op/='pack'.or..not.allocated(e%args))cycle
        if(valid_record_pack_descriptor(good,e,r))exit
        end associate
    end do
    call expect(r<=good%ne)
    a=good%expressions(r)%args(1);b=good%expressions(r)%args(2)
    do j=1,5
        bad=good
        select case(j)
        case(1);bad%expressions(b)%generic_id=0
                bad%expressions(b)%rank=0
        case(2);bad%expressions(b)%args(1)=bad%expressions(b)%args(2)
        case(3);bad%code(good%procedures(good%expressions(b)%symbol)%first+1)%target=0
        case(4);bad%expressions(a)%column=good%expressions(a)%column+1
        case(5);bad%code(good%procedures(good%expressions(b)%symbol)%first)%op=op_print
        end select
        if(j/=4)call expect(.not.valid_record_pack_descriptor(bad,bad%expressions(r),r))
        d=diagnostic_t();call verify_frontend(source,bad,d)
        call expect(d%code/=0)
    end do
    print '(a,i0)','PASS: ordinary optional PACK mask assertions: ',checks
contains
    subroutine expect(ok)
        logical,intent(in)::ok
        if(ok)then
            checks=checks+1
            return
        end if
        print *,j,checks
        if(allocated(d%message))print *,d%message
        error stop 1
    end subroutine
end program
