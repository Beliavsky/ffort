! SPDX-License-Identifier: MIT
program test_fixed_form
    use fi_ir,only:diagnostic_t
    use fi_limits,only:max_source_bytes
    use fi_fixed_form
    implicit none
    character(*),parameter::nl=new_line('a')
    type(diagnostic_t)::d
    character(:),allocatable::text,raw
    integer::checks=0
    call check(is_fixed_filename('x.f'),'f suffix')
    call check(is_fixed_filename('dir.with.dot/x.FOR'),'case-insensitive for suffix')
    call check(is_fixed_filename('x.FtN'),'case-insensitive ftn suffix')
    call check(.not.is_fixed_filename('x.f90'),'free suffix')
    call check(.not.is_fixed_filename('dir.f/x'),'directory suffix ignored')
    call check(is_fixed_filename('x.f '),'Fortran blank-padded suffix comparison')
    call good('      program p'//nl//'      end'//nl,'      program p'//nl//'      end'//nl,'physical coordinates')
    call good('C comment'//nl//'c comment'//nl//'* comment'//nl//'! comment'//nl,nl//nl//nl//nl,'comment physical lines')
    call good('     0x=1'//nl,'      x=1'//nl,'zero continuation column means initial')
    call good('      x=20+'//nl//'C comment'//nl//'     1 22'//nl, &
              '      x=20+&'//nl//nl//'       22'//nl,'continuation without line collapse')
    call good('  100 format(i2)'//nl,'  100 format(i2)'//nl,'label columns unchanged')
    call good('      x=1'//repeat(' ',63)//'99999999'//nl,'      x=1'//nl,'sequence field ignored')
    call good('      x=1'//achar(13)//nl,'      x=1'//nl,'CRLF normalization')
    call good('      print *,"!DEC$ &" ! comment'//nl,'      print *,"!DEC$ &"'//nl,'quoted directive/comment/amp literal')
    call good('      print *,"it""s"'//nl,'      print *,"it""s"'//nl,'doubled quotes')
    call bad('     1 x=1'//nl,'preceding statement',1,6)
    call bad('D     x=1'//nl,'debug',1,1)
    call bad('!DEC$ FREEFORM'//nl,'directives',1,1)
    call bad('      !DIR$ FREEFORM'//nl,'directives',1,7)
    call bad('      print *,"x'//nl,'character literals',1,15)
    call bad('      x=1'//nl//'     1 2'//nl,'Split tokens',2,8)
    call bad('      x=a*'//nl//'     1 *b'//nl,'Split tokens',2,8)
    call bad('      x=1 2'//nl,'Embedded blanks',1,11)
    call bad('      inte ger x'//nl,'Embedded blanks',1,12)
    call bad('      x=4Htest'//nl,'Hollerith',1,9)
    call bad('     '//achar(9)//'x=1'//nl,'without tabs',1,6)
    call bad(' 1 2  continue'//nl,'labels',1,4)
    call bad('    A continue'//nl,'label field',1,5)
    call bad('  1001x=1'//nl,'cannot carry a label',1,1)
    raw=repeat(' ',max_source_bytes+1)
    d=diagnostic_t();call normalize_fixed_source(raw,text,d)
    call check(d%code/=0.and.index(d%message,'byte limit')>0,'original cap')
    print *,checks,' fixed-form normalization checks passed'
contains
    subroutine good(input,wanted,label)
        character(*),intent(in)::input,wanted,label
        d=diagnostic_t();call normalize_fixed_source(input,text,d)
        call check(d%code==0,label//' accepted')
        if(d%code==0)call check(text==wanted,label//' exact normalization')
    end subroutine
    subroutine bad(input,fragment,line,column)
        character(*),intent(in)::input,fragment
        integer,intent(in)::line,column
        d=diagnostic_t();call normalize_fixed_source(input,text,d)
        call check(d%code==1,fragment//' rejected')
        call check(index(d%message,fragment)>0.and.d%line==line.and.d%column==column,fragment//' original location')
    end subroutine
    subroutine check(ok,label)
        logical,intent(in)::ok
        character(*),intent(in)::label
        checks=checks+1
        if(.not.ok)then
            print *,'FAIL ',label
            if(allocated(d%message))print *,d%message,d%line,d%column
            error stop 1
        end if
    end subroutine
end program
