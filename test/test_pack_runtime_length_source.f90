! SPDX-License-Identifier: MIT
program test_pack_runtime_length_source
 use fortfront_compiler,only:compiler_frontend_result_t,compiler_frontend_options_t, &
  compile_frontend_from_string,INPUT_MODE_STANDARD,OPERATING_MODE_STRICT
 use fi_ir
 use fi_parser,only:parse_subset
 use fi_frontend,only:verify_frontend
 implicit none
 character(*),parameter::nl=new_line('a')
 character(*),parameter::source='program p'//nl// &
  'character(:),allocatable::a(:),v(:)'//nl// &
  'logical::m(2),other(2)'//nl// &
  'a=[character(2)::"ab","cd"]'//nl// &
  'v=[character(2)::"ef","gh"]'//nl// &
  'm=[.true.,.false.]'//nl//'other=.false.'//nl// &
  'print *,len(pack(a,m,v))'//nl//'end program'
 character(*),parameter::dead_source='program p'//nl// &
  'character(:),allocatable::a(:),v(:)'//nl//'logical::m(2)'//nl// &
  'print *,kind(pack(a,m,v))'//nl//'end program'
 character(:),allocatable::binding_source
 type(program_t)::p,bad,dead
 type(diagnostic_t)::d
 integer::root,a,m,v,j,spare,checks,dead_root
 checks=0
 call parse_subset(source,p,d)
 call expect(d%code==0,'dynamic PACK source parses')
 call verify_frontend(source,p,d)
 call expect(d%code==0,'dynamic PACK source verifies')
 root=pack_root(p);call expect(root>0,'PACK source root exists')
 a=p%expressions(root)%args(1);m=p%expressions(root)%args(2);v=p%expressions(root)%args(3)
 call expect(p%expressions(root)%character_len==-1,'runtime length cache remains unknown')
 bad=p;bad%expressions(root)%character_len=2
 call reject('forged known result length')
 bad=p;bad%expressions(root)%character_len=-2
 call reject('noncanonical unknown result length')
 bad=p;bad%expressions(root)%rank=0
 call reject('forged scalar result')
 bad=p;bad%expressions(root)%extent=0
 call reject('forged empty result cache')
 bad=p;bad%expressions(root)%dims(1)=2
 call reject('nonneutral result dimension cache')
 bad=p;bad%expressions(root)%real_kind=8
 call reject('forged CHARACTER kind')
 bad=p;bad%expressions(root)%length_expr=a
 call reject('spurious result length expression')
 bad=p;bad%expressions(v)%character_len=-2
 call reject('noncanonical VECTOR unknown length')
 bad=p;bad%expressions(a)%character_len=65537
 call reject('oversized ARRAY length cache')
 bad=p;bad%expressions(root)%args(1)=v;bad%expressions(root)%args(3)=a
 call reject('ARRAY VECTOR source binding swap')
 spare=0
 do j=1,p%ns
  if(p%symbols(j)%name=='other')spare=j
 enddo
 call expect(spare>0,'alternate mask source exists')
 bad=p;bad%expressions(m)%symbol=spare
 call reject('same-shape MASK source binding substitution')
 d=diagnostic_t();call parse_subset(dead_source,dead,d)
 call expect(d%code==0,'dead KIND PACK parses')
 call verify_frontend(dead_source,dead,d)
 call expect(d%code==0,'dead KIND PACK verifies')
 dead_root=pack_root(dead);call expect(dead_root>0,'dead KIND PACK root exists')
 dead%expressions(dead_root)%character_len=2
 d=diagnostic_t();call verify_frontend(dead_source,dead,d)
 call expect(d%code/=0,'dead KIND still rejects forged PACK length')
 binding_source='program p'//nl//'character(2)::a(2)'//nl// &
  "a=['aa','bb']"//nl//'call probe(a)'//nl//'contains'//nl// &
  'subroutine probe(x)'//nl//'character(*),intent(in)::x(:)'//nl// &
  'call inspect(pack(mask=.true.,array=x),len(x))'//nl//'end subroutine'//nl// &
  'subroutine inspect(y,n)'//nl//'character(*),intent(in)::y(:)'//nl// &
  'integer,intent(in)::n'//nl//'if(len(y)/=n)error stop 1'//nl//'end subroutine'//nl//'end program'
 d=diagnostic_t();call parse_subset(binding_source,bad,d)
 call expect(d%code==0,'keyword PACK assumed-length actual parses')
 call verify_frontend(binding_source,bad,d)
 call expect(d%code==0,'keyword PACK and default LEN actual verify')
 call producer_kind('len(x)', 'integer', .true., 'producer default LEN INTEGER4 actual')
 call producer_kind('len(x,kind=8)', 'integer(8)', .true., 'producer LEN KIND8 actual')
 call producer_kind('len(kind=8,string=x)', 'integer(8)', .true., 'producer reordered LEN KIND8 actual')
 call producer_kind('len(x)', 'integer(8)', .false., 'producer default LEN rejects INTEGER8 dummy')
 call producer_kind('len(x,kind=8)', 'integer', .false., 'producer LEN KIND8 rejects INTEGER4 dummy')
 print *,checks,' runtime-length PACK source checks passed' 
contains
 subroutine producer_kind(actual,decl,want,label)
 character(*),intent(in)::actual,decl,label
 logical,intent(in)::want
 type(compiler_frontend_result_t)::front
 type(compiler_frontend_options_t)::opts
 character(:),allocatable::text
 text='program p'//nl//'character(2)::x'//nl//'call inspect('//actual//')'//nl// &
  'contains'//nl//'subroutine inspect(n)'//nl//decl//',intent(in)::n'//nl// &
  'print *,n'//nl//'end subroutine'//nl//'end program'
 opts%input_mode=INPUT_MODE_STANDARD;opts%operating_mode=OPERATING_MODE_STRICT
 call compile_frontend_from_string(text,front,opts)
 if(front%success().neqv.want)then
  if(allocated(front%error_msg))print *,front%error_msg
 endif
 call expect(front%success().eqv.want,label)
 end subroutine
 integer function pack_root(prog)result(r)
 type(program_t),intent(in)::prog
 integer::k
 r=0
 do k=1,prog%ne
  if(prog%expressions(k)%kind==ex_call.and.prog%expressions(k)%op=='pack')r=k
 enddo
 end function
 subroutine reject(label)
 character(*),intent(in)::label
 d=diagnostic_t();call verify_frontend(source,bad,d)
 call expect(d%code/=0,label)
 end subroutine
 subroutine expect(ok,label)
 logical,intent(in)::ok
 character(*),intent(in)::label
 if(.not.ok)then
  print *,'FAIL: ',label
  if(allocated(d%message))print *,d%message
  stop 1
 endif
 checks=checks+1
 end subroutine
end program
