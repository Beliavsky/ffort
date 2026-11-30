! SPDX-License-Identifier: MIT
program test_inquire_expression_source
 use fi_ir
 use fi_parser,only:parse_subset
 use fi_frontend,only:verify_frontend
 implicit none
 character(*),parameter::nl=new_line('a')
 character(*),parameter::source='program p'//nl// &
  'character(8)::xfile,other'//nl//'integer::nlen,otherlen,ios'//nl// &
  'logical::tf,otherflag'//nl//'nlen=5'//nl//'otherlen=5'//nl// &
  'if(nlen>0)then'//nl//'if(nlen>1)then'//nl// &
  'inquire(file=xfile(1:nlen-1),exist=tf,iostat=ios)'//nl// &
  'end if'//nl//'end if'//nl// &
  'inquire(file=other(1:otherlen-1),exist=otherflag)'//nl// &
  'inquire(file=xfile(1:nlen-1),exist=tf)'//nl//'end program'
 type(program_t)::p,bad
 type(diagnostic_t)::d
 integer::pc,pc2,pc3,e,e2,e3,lo,hi,j,checks,s_other,s_otherlen,s_flag,s_nlen
 checks=0
 call parse_subset(source,p,d)
 call expect(d%code==0,'substring INQUIRE parses')
 call verify_frontend(source,p,d)
 call expect(d%code==0,'nested IF substring INQUIRE verifies')
 pc=0;pc2=0;pc3=0
 do j=1,p%nc
  if(p%code(j)%op/=op_inquire_exist)cycle
  if(pc==0)then
   pc=j
  else if(pc2==0)then
   pc2=j
  else
   pc3=j
  endif
 enddo
 call expect(pc>0.and.pc2>0,'two source occurrences exist')
 e=p%code(pc)%a;e2=p%code(pc2)%a;e3=p%code(pc3)%a
 lo=p%expressions(e)%left;hi=p%expressions(e)%right
 call expect(p%expressions(e)%kind==ex_substring.and.lo>0.and.hi>0,'substring tree exists')
 s_other=0;s_otherlen=0;s_flag=0;s_nlen=0
 do j=1,p%ns
  select case(p%symbols(j)%name)
  case('other');s_other=j
  case('otherlen');s_otherlen=j
  case('otherflag');s_flag=j
  case('nlen');s_nlen=j
  end select
 enddo
 call expect(min(s_other,s_otherlen,s_flag,s_nlen)>0,'alternate declarations exist')
 bad=p;bad%expressions(e)%symbol=s_other
 call reject('same type FILE base substitution')
 bad=p;bad%code(pc)%a=e2
 call reject('different FILE source occurrence substitution')
 bad=p;bad%expressions(e)%line=p%expressions(e2)%line
 bad%expressions(e)%column=p%expressions(e2)%column
 call reject('FILE occurrence coordinate substitution')
 bad=p;bad%expressions(e)%left=hi;bad%expressions(e)%right=lo
 call reject('substring bound order substitution')
 bad=p;bad%expressions(e)%left=0
 call reject('explicit lower bound omission')
 bad=p;bad%expressions(e)%right=0
 call reject('explicit upper bound omission')
 bad=p;bad%expressions(e)%right=p%expressions(e2)%right
 call reject('upper bound source occurrence substitution')
 bad=p
 do j=1,bad%ne
  if(bad%expressions(j)%kind==ex_variable.and.bad%expressions(j)%symbol==s_nlen)then
   bad%expressions(j)%symbol=s_otherlen
  endif
 enddo
 call reject('upper bound declaration substitution')
 bad=p;bad%expressions(p%code(pc)%b)%symbol=s_flag
 call reject('EXIST target declaration substitution')
 bad=p;bad%expressions(e)%character_len=4
 call reject('forged substring length cache')
 bad=p;bad%expressions(e)%rank=1
 call reject('forged FILE rank')
 bad=p;bad%expressions(e)%third=e2
 call reject('forged substring expression base')
 bad=p;bad%expressions(e)%stride=lo
 call reject('forged substring stride')
 bad=p;bad%expressions(lo)%scope=bad%expressions(lo)%scope+1
 call reject('bound lexical execution owner substitution')
 bad=p;bad%code(pc)%a=e3
 call reject('identical FILE occurrence root copy')
 bad=p;bad%code(pc)%a=e3;bad%code(pc3)%a=e
 call reject('identical FILE occurrence root swap')
 bad=p;bad%expressions(e)%left=p%expressions(e3)%left
 call reject('identical lower bound occurrence copy')
 bad=p;bad%expressions(lo)%line=bad%expressions(p%expressions(e3)%left)%line
 call reject('identical lower bound coordinate copy')
 bad=p;bad%expressions(hi)%line=bad%expressions(p%expressions(e3)%right)%line
 call reject('identical upper bound operator coordinate copy')
 call positive('f( &'//nl//' 1:n-1)','continued lower bound')
 call positive('f(1: &'//nl//' n-1)','continued upper bound')
 call positive('f((1):(n-1))','parenthesized bounds')
 call positive('f(+1:n-1)','unary plus bound')
 call positive('f(-1:n-1)','unary minus bound')
 print *,checks,' INQUIRE expression source checks passed' 
contains
 subroutine positive(file,label)
 character(*),intent(in)::file,label
 character(:),allocatable::text
 text='program p'//nl//'character(8)::f'//nl//'integer::n'//nl// &
  'logical::tf'//nl//'n=5'//nl//'inquire(file='//file//',exist=tf)'//nl//'end program'
 d=diagnostic_t();call parse_subset(text,bad,d)
 call expect(d%code==0,label//' parses')
 call verify_frontend(text,bad,d)
 call expect(d%code==0,label//' verifies')
 end subroutine
 subroutine reject(label)
 character(*),intent(in)::label
 d=diagnostic_t()
 call verify_frontend(source,bad,d)
 call expect(d%code/=0,label)
 end subroutine
 subroutine expect(ok,label)
 logical,intent(in)::ok
 character(*),intent(in)::label
 if(.not.ok)then
  print *,'FAILED: ',label
  print *,d%message
  error stop 1
 endif
 checks=checks+1
 end subroutine
end program
