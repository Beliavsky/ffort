module kinds
    implicit none
    integer, parameter :: rp=kind(1.0)
end module

module data_cells
    use kinds
    implicit none
    integer :: calls
    real(rp) :: scale
end module

subroutine compute(offset,ans)
    use kinds
    use data_cells
    implicit none
    real(rp), intent(in) :: offset
    real(rp), intent(out) :: ans
    calls=calls+1
    ans=scale*offset+real(calls,rp)
end subroutine

program witness
    use kinds
    use data_cells
    implicit none
    real(rp) :: y
    calls=0
    scale=2.5_rp
    call compute(2.0_rp,y)
    print '(i3,f8.2)', calls,y
    call compute(4.0_rp,y)
    print '(i3,f8.2)', calls,y
end program
