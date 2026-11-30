! SPDX-License-Identifier: MIT
! This file is a standalone synthetic GNU/FortFront reference.
program mixed_internal_out_gnu_reference
    implicit none
    character(7), allocatable :: labels(:)
    real(4), allocatable :: scores(:)
    real(8), allocatable :: rows(:,:)
    call read_element(labels,scores)
    if(lbound(labels,1)/=-2.or.lbound(scores,1)/=5) error stop 1
    if(labels(-2)/='alpha'.or.labels(-1)/='keep') error stop 2
    if(scores(5)/=1.25_4.or.scores(6)/=9.0_4) error stop 3
    print '(a,1x,f5.2)',trim(labels(-2)),scores(5)
    call read_empty_letters(rows)
    if(lbound(rows,1)/=-1.or.lbound(rows,2)/=7) error stop 4
    if(rows(-1,7)/=2.5_8.or.rows(-1,8)/=-3.0_8.or.rows(0,7)/=9.0_8) error stop 5
    print '(2(f5.2,1x),f5.2)',rows(-1,7),rows(-1,8),rows(0,7)
contains
    subroutine read_element(names, values)
        character(*), allocatable, intent(out) :: names(:)
        real(4), allocatable, intent(out) :: values(:)
        character(24) :: rec
        integer :: i,j,ios
        allocate(names(-2:0),values(5:7))
        names='keep'
        values=9.0_4
        i=-2
        j=5
        rec="'alpha' 1.25"
        read(rec,*,iostat=ios) names(i),values(j)
        if(ios/=0) error stop 6
        rec=", /"
        read(rec,*,iostat=ios) names(i),values(j)
        if(ios/=0) error stop 7
        ! The values of input-list items after EOF are not portable.
        ! Use otherwise unread cells for this separate status test.
        i=0
        j=7
        rec=''
        read(rec,*,iostat=ios) names(i),values(j)
        if(ios>=0) error stop 8
    end subroutine
    subroutine read_empty_letters(values)
        real(8), allocatable, intent(out) :: values(:,:)
        character(7), allocatable :: names(:)
        character(24) :: rec
        integer :: j,ios
        allocate(names(0),values(-1:0,7:8))
        values=9.0_8
        j=-1
        rec='2.5 -3'
        read(rec,*,iostat=ios) names,values(j,:)
        if(ios/=0) error stop 9
        if(size(names)/=0) error stop 10
    end subroutine
end program
