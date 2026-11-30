program test_ode_stepper_prototype
    use iso_fortran_env, only: int64
    use fi_ir
    implicit none
    type(module_external_interface_t) :: valid, changed, integrator
    integer :: k
    do k=4,8,4
        valid=module_external_interface_t(n=9,name='step',owner=1,line=3,column=2)
        valid%names(:9)=[character(63)::'y','dydx','x','htry','eps','yscal','hdid','hnext','derivs']
        valid%types(:8)=ty_real
        valid%kinds(:8)=k
        valid%intents(:8)=[3,1,3,1,1,1,2,2]
        valid%ranks(:8)=[1,1,0,0,0,1,0,0]
        valid%dimensions(1,:8)=-int(valid%ranks(:8),int64)
        allocate(valid%callbacks(1))
        associate(d=>valid%callbacks(1))
        d%argument=9;d%n=3
        d%names(:3)=[character(63)::'x','y','dydx']
        d%types(:3)=ty_real;d%kinds(:3)=k;d%intents(:3)=[1,1,2];d%ranks(:3)=[0,1,1]
        d%dimensions(1,2:3)=-1_int64
        end associate
        if(.not.ode_stepper_prototype(valid)) error stop 1
        changed=valid;changed%intents(8)=3
        if(ode_stepper_prototype(changed)) error stop 2
        changed=valid;changed%ranks(6)=0
        if(ode_stepper_prototype(changed)) error stop 3
        changed=valid;changed%callbacks(1)%argument=8
        if(ode_stepper_prototype(changed)) error stop 4
        changed=valid;changed%callbacks(1)%kinds(:3)=12-k
        if(ode_stepper_prototype(changed)) error stop 5
        changed=valid;changed%callbacks(1)%intents(3)=3
        if(ode_stepper_prototype(changed)) error stop 6
        changed=valid;deallocate(changed%callbacks)
        if(ode_stepper_prototype(changed)) error stop 7
        integrator=module_external_interface_t(n=8,name='integrate',owner=1,line=3,column=2)
        integrator%names(:8)=[character(63)::'y','x1','x2','eps','h1','hmin','derive','step']
        integrator%types(:6)=ty_real
        integrator%kinds(:6)=k
        integrator%intents(:6)=[3,1,1,1,1,1]
        integrator%ranks(1)=1
        integrator%dimensions(1,1)=-1_int64
        allocate(integrator%callbacks(2))
        integrator%callbacks(1)=valid%callbacks(1)
        integrator%callbacks(1)%argument=7
        associate(step=>integrator%callbacks(2))
        step%argument=8;step%n=valid%n
        step%names=valid%names
        step%types=valid%types;step%kinds=valid%kinds;step%intents=valid%intents
        step%ranks=valid%ranks;step%dimensions=valid%dimensions
        allocate(step%children(1))
        step%children(1)=prototype_callback_leaf(valid%callbacks(1))
        end associate
        if(.not.ode_integrator_prototype(integrator)) error stop 8
        changed=integrator;changed%callbacks(2)%children(1)%intents(3)=3
        if(ode_integrator_prototype(changed)) error stop 9
        changed=integrator;changed%kinds(2)=12-k
        if(ode_integrator_prototype(changed)) error stop 10
        changed=integrator;changed%intents(1)=1
        if(ode_integrator_prototype(changed)) error stop 11
        changed=integrator;changed%callbacks(1)%argument=8
        if(ode_integrator_prototype(changed)) error stop 12
    end do
end program
