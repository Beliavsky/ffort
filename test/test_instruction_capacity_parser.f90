! SPDX-License-Identifier: MIT
program test_instruction_capacity_parser
 use fi_ir
 use fi_parser,only:parse_subset
 implicit none
 character(*),parameter::nl=new_line('a')
 character(:),allocatable::source
 type(program_t)::p
 type(diagnostic_t)::d
 integer::checks=0,j
 call check(max_instructions==32768,'bounded instruction capacity')
 call check(max_expressions==131072,'bounded expression capacity')
 call check(max_blocks==4000,'independent BLOCK cap unchanged')
 source='program p'//nl//repeat('continue'//nl,8001)//'end program'
 call parse_subset(source,p,d);call check(d%code==0.and.p%nc==8001,'cross former instruction cap')
 source='program p'//nl//repeat('continue'//nl,max_instructions)//'end program'
 call parse_subset(source,p,d);call check(d%code==0,'exact cap parse')
 call check(p%nc==max_instructions.and.p%ne==0,'exact cap with no expression pressure')
 source='program p'//nl//repeat('continue'//nl,max_instructions+1)//'end program'
 call parse_subset(source,p,d);call check(d%code/=0,'cap plus one rejection')
 call check(allocated(d%message),'overflow diagnostic available')
 call check(index(d%message,'Instruction limit exceeded')>0,'precise capacity diagnostic')
 source='program p'//nl//'integer::x'//nl//'x=1'//nl//'if(x==1)then'//nl//repeat('continue'//nl,4100)
 do j=2,40
 source=source//'else if(x=='//number(j)//')then'//nl//'continue'//nl
 enddo
 source=source//'else'//nl//'continue'//nl//'end if'//nl//'end program'
 call parse_subset(source,p,d);call check(d%code==0.and.p%nc>4000,'large IF jump patch list')
 call check(all(p%code(1:p%nc)%target<=p%nc+1),'patched branch targets bounded')
 source='program p'//nl//'integer::x'//nl//'x=1'//nl//'select case(x)'//nl
 do j=1,64
 source=source//'case('//number(j)//')'//nl//'continue'//nl
 enddo
 source=source//'case default'//nl//'continue'//nl//'end select'//nl//'end program'
 call parse_subset(source,p,d);call check(d%code==0,'64 SELECT ranges plus DEFAULT preserved')
 call parse_subset('program p'//nl//'continue'//nl//'end program',p,d)
 call check(d%code==0.and.p%nc==1,'clean retry')
 print *,checks,' instruction capacity parser checks passed'
contains
 function number(i)result(s)
 integer,intent(in)::i
 character(:),allocatable::s
 character(20)::buf
 write(buf,'(i0)')i;s=trim(buf)
 end function
 subroutine check(ok,label)
 logical,intent(in)::ok
 character(*),intent(in)::label
 checks=checks+1
 if(ok)return
 print *,'FAILED ',checks,label
 if(allocated(d%message))print *,d%message
 error stop 1
 end subroutine
end program
