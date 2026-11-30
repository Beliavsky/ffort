! SPDX-License-Identifier: MIT
program test_vector_result_scatter_guard
    use fi_driver, only: compile_program
    use fi_frontend, only: verify_frontend
    use fi_ir, only: program_t, diagnostic_t, valid_numeric_scatter, op_print, ex_section
    use fi_runtime, only: execute_program
    implicit none
    character(*), parameter :: nl=new_line('a')
    character(*), parameter :: source= &
        'module selectors'//nl// &
        '  implicit none'//nl// &
        '  private'//nl// &
        '  public :: pick'//nl// &
        '  interface pick'//nl// &
        '    module procedure packed,decoy'//nl// &
        '  end interface'//nl// &
        'contains'//nl// &
        '  function packed(mask) result(indices)'//nl// &
        '    logical, intent(in) :: mask(:)'//nl// &
        '    integer :: indices(count(mask)),i,k'//nl// &
        '    k=0'//nl// &
        '    do i=1,size(mask)'//nl// &
        '      if (mask(i)) then'//nl// &
        '        k=k+1'//nl// &
        '        indices(k)=i-2'//nl// &
        '      end if'//nl// &
        '    end do'//nl// &
        '  end function'//nl// &
        '  function decoy(n,mask) result(value)'//nl// &
        '    integer, intent(in) :: n'//nl// &
        '    logical, intent(in) :: mask(:)'//nl// &
        '    integer :: value'//nl// &
        '    value=n+count(mask)'//nl// &
        '  end function'//nl// &
        'end module'//nl// &
        'program main'//nl// &
        '  use selectors, only: pick'//nl// &
        '  implicit none'//nl// &
        '  logical :: flags(4)'//nl// &
        '  real :: values(-1:2)'//nl// &
        '  flags=[.true.,.false.,.true.,.false.]'//nl// &
        '  if (pick(1,flags)/=3) error stop 1'//nl// &
        '  values=0.0'//nl// &
        '  values(pick(flags))=7.0'//nl// &
        '  if (any(values/=[7.0,0.0,7.0,0.0])) error stop 2'//nl// &
        '  print ''(a)'',''PASS'''//nl// &
        'end program'//nl

    type(program_t) :: p, bad
    type(diagnostic_t) :: diag
    integer :: i, pc, sel, f, mask, actual, res, body_pc
    call compile_program(source,p,diag)
    if(diag%code/=0)then
        print *,diag%message
        error stop 'valid scatter program did not compile'
    end if
    pc=0
    do i=1,p%nc
        if(.not.valid_numeric_scatter(p,p%code(i)))cycle
        if(pc/=0)error stop 'expected one scatter'
        pc=i
    end do
    if(pc==0)error stop 'missing proved scatter'
    sel=p%expressions(p%code(pc)%c)%left
    f=p%expressions(sel)%symbol
    mask=p%procedures(f)%args(1)
    actual=p%expressions(sel)%args(1)
    res=p%procedures(f)%result_symbol
    body_pc=p%procedures(f)%first
    call execute_program(p,diag)
    if(diag%code/=0)then
        print *,diag%message
        error stop 'valid scatter program did not execute'
    end if

    bad=p
    bad%expressions(sel)%generic_id=0
    call reject('private specific without its generic')

    bad=p
    bad%expressions(sel)%extent=2
    call reject('forged known result extent')

    bad=p
    bad%symbols(mask)%dummy_intent=3
    call reject('writable mask formal')

    bad=p
    bad%expressions(actual)%kind=ex_section
    call reject('section instead of a private whole mask')

    bad=p
    bad%symbols(res)%is_pointer=.true.
    call reject('pointer result')

    bad=p
    bad%code(body_pc)%op=op_print
    if(.not.valid_numeric_scatter(bad,bad%code(pc),check_effects=.false.)) &
        error stop 'unfinished structural proof unexpectedly inspects body'
    call reject('reachable output effect')

    bad=p
    bad%procedures(f)%is_recursive=.true.
    call reject('unproved recursion')

    print '(a)','PASS: vector-result scatter and seven malformed IR guards'
contains
    subroutine reject(label)
        character(*), intent(in) :: label
        if(valid_numeric_scatter(bad,bad%code(pc)))then
            print *,label
            error stop 'IR proof accepted malformed selector'
        end if
        diag=diagnostic_t()
        call verify_frontend(source,bad,diag)
        if(diag%code==0)then
            print *,label
            error stop 'adapter accepted malformed selector'
        end if
        diag=diagnostic_t()
        call execute_program(bad,diag)
        if(diag%code/=2)then
            print *,label,diag%code
            error stop 'executor accepted malformed selector'
        end if
    end subroutine
end program
