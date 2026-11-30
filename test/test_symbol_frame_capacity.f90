! SPDX-License-Identifier: MIT
program test_symbol_frame_capacity
    use, intrinsic :: iso_fortran_env, only: int64
    use fi_ir, only: program_t, diagnostic_t, value_t, op_assign, max_symbols
    use fi_parser, only: parse_subset
    use fi_runtime, only: execute_program, evaluate_constant
    implicit none
    type(program_t)::p
    type(diagnostic_t)::d
    type(value_t)::v
    integer(int64)::slots,old_ledger(2)
    integer::j,root
    character(*),parameter::nl=new_line('a')
    integer(int64),parameter::high=532480_int64
    if(max_symbols/=16384)stop 1
    call parse_subset('program stress'//nl//'implicit none'//nl//'integer::x'//nl//'x=17'//nl//'end program',p,d)
    if(d%code/=0.or.p%ns/=1)stop 2
    root=0
    do j=1,p%nc
        if(p%code(j)%op==op_assign)root=p%code(j)%a
    end do
    if(root<1)stop 3
    old_ledger=0;slots=high-1
    call execute_program(p,d,base_frame_ledger=old_ledger,symbol_frame_ledger=slots)
    if(d%code/=0.or.slots/=high-1.or.any(old_ledger/=0))stop 4
    call evaluate_constant(p,root,v,d,base_frame_ledger=old_ledger,symbol_frame_ledger=slots)
    if(d%code/=0.or.v%i/=17.or.slots/=high-1.or.any(old_ledger/=0))stop 5
    slots=high
    call execute_program(p,d,base_frame_ledger=old_ledger,symbol_frame_ledger=slots)
    if(d%code==0.or.slots/=high.or.any(old_ledger/=0))stop 6
    if(index(d%message,'live runtime symbol slot limit')==0)stop 7
    d=diagnostic_t()
    call evaluate_constant(p,root,v,d,base_frame_ledger=old_ledger,symbol_frame_ledger=slots)
    if(d%code==0.or.slots/=high.or.any(old_ledger/=0))stop 8
    if(index(d%message,'live runtime symbol slot limit')==0)stop 9
    d=diagnostic_t();slots=-1
    call execute_program(p,d,base_frame_ledger=old_ledger,symbol_frame_ledger=slots)
    if(d%code==0.or.slots/=-1.or.any(old_ledger/=0))stop 10
    if(index(d%message,'invalid runtime symbol frame slot ledger')==0)stop 11
    print '(a)','PASS: runtime symbol slot ledger boundary, constant calls, cleanup and independent expression/code ledger'
end program
