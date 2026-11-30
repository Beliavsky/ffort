integer function wrap(value, lo, hi) result(w)
    implicit none
    integer :: value, lo, hi, residue
    if (hi == lo) then
        w=lo
    else
        w=lo+residue(value-lo,hi-lo+1)
    end if
end function wrap
