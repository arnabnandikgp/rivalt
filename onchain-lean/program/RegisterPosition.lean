import RegisterPositionWrite

namespace Program.RegisterPosition
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance RegisterPositionGuard

abbrev ix : Bytes := [79,3,230,252,157,180,157,189]
abbrev count (a : Raw) := Wire.read a.data 54 2
abbrev word (a p : Raw) := RegisterShard.value p.account.key (field a 42 4)
def chosen (a p : Raw) := UInt16.ofNat ((word a p).toNat &&& (count a-1))
def agrees (hash : Registry.Digest) (a p : Raw) :=
  hash (RegisterSlices.message p.account.key (field a 42 4)) = some (word a p)

def data (a p : Raw) (b : UInt8) :=
  RegisterExec.record p.account.key (field a 10 32) 0 (field a 42 4) (chosen a p) b
def initialized (e : Env) (a p d : Raw) (b : UInt8) : Raw :=
  {d with account := {d.account with program := e.runtime.clearing},data := data a p b}

theorem range {a : Raw} (p : Raw) (valid : RegisterShard.valid (count a)) :
    (chosen a p).toNat = (word a p).toNat &&& (count a-1) ∧ (chosen a p).toNat < count a := by
  have inRange := Registry.shardRange (word a p).toNat (count a) valid
  have bound : count a ≤ 32 := by simp [RegisterShard.valid] at valid;omega
  rw [chosen,UInt16.toNat_ofNat',Nat.mod_eq_of_lt (by omega)]
  exact ⟨rfl,inRange⟩

theorem host (e : Env) (hash : Registry.Digest) (o a m p d y out : Raw) (bind : agrees hash a p) :
    Registry.dispatch e hash ix [o,a,m,p,d,y] = some ([o,a,m,p,out,y],[]) ↔
    CreateFresh.Ready o d y 0 ∧ eligible e a m p ∧ RegisterShard.valid (count a) ∧
    ∃ b, e.derive (RegisterExec.seeds p) = some (d.account.key,b) ∧ out = initialized e a p d b := by
  unfold agrees RegisterSlices.message at bind
  rw [List.append_assoc] at bind
  by_cases valid : RegisterShard.valid (count a) = true
  · have h := (range p valid).1
    simp [RegisterShard.valid,count] at valid
    unfold count at h
    simp [Registry.dispatch,ix,Registry.positionRecord,guard,Option.bind_eq_some_iff,
      Creation.init_iff,CreateFresh.Ready,eligible,position,isoSeeds,RegisterExec.seeds,initialized,
      data,RegisterExec.record,RegisterExec.prefixBytes,List.append_assoc,Registry.execution,
      bind,RegisterShard.valid,count,valid,h]
    exact ⟨fun ⟨pay,⟨lay,user,eq,rc,key,state,mid,flat⟩,prog,wr,ex,sz,witness⟩ =>
        ⟨⟨pay,wr,prog,sz,ex⟩,⟨lay,user,eq,rc,key,state,mid,flat⟩,witness⟩,
      fun ⟨⟨pay,wr,prog,sz,ex⟩,⟨lay,user,eq,rc,key,state,mid,flat⟩,witness⟩ =>
        ⟨pay,⟨lay,user,eq,rc,key,state,mid,flat⟩,prog,wr,ex,sz,witness⟩⟩
  · have invalid : [1,2,4,8,16,32].contains (Wire.read a.data 54 2) = false :=
      Bool.eq_false_iff.mpr valid
    simp only [Registry.dispatch,Registry.positionRecord,RegisterShard.valid,count,invalid,
      Bool.and_false,Bool.false_eq_true,false_and,and_false]
    simp [guard,Option.bind_eq_some_iff]

def place (l ip d : Ptr) : SolanaM Unit := do
  storeU16 (AccountView.dataPtr d) 79 (← Register.shard (AccountView.dataPtr l) ip)

def complete (l ip d : Ptr) : SolanaM Unit := do
  RegisterPositionWrite.fields d (AccountView.dataPtr l)
  place l ip d

theorem parts (g l ma ip d sys pid : Ptr) :
    Register.position g l ma ip d sys pid =
    (Register.execution g ip d sys pid >>= fun _ =>
      guards l ma ip pid >>= fun _ => complete l ip d) := by
  simp only [guards,isolated,RegisterLookup.isoKey,active,complete,RegisterPositionWrite.fields,
    place,GovernRole.assoc]
  rfl

theorem run {s post : SvmState} {g l ma ip d sys pid : Ptr} {o dst y : Raw}
    (h : CreateFresh.Linked s g d sys o dst y 0) :
    Register.position g l ma ip d sys pid s = .ok () post ↔
    ∃ b w t u, RegisterExec.Open s w g ip d sys pid b ∧ RegisterExec.save ip d b w = .ok () t ∧
      guards l ma ip pid t = .ok () u ∧ complete l ip d u = .ok () post := by
  rw [parts]
  simp only [bind_ok_iff,OwnerContext.one,RegisterExec.run h]
  constructor
  · rintro ⟨t,⟨b,w,op,save⟩,u,valid,last⟩
    exact ⟨b,w,t,u,op,save,valid,last⟩
  · rintro ⟨b,w,t,u,op,save,valid,last⟩
    exact ⟨t,⟨b,w,op,save⟩,u,valid,last⟩

abbrev payer (i : Ptr) (xs : List SerializedAccSpec) := accPtr i xs 0
abbrev layout (i : Ptr) (xs : List SerializedAccSpec) := accPtr i xs 1
abbrev margin (i : Ptr) (xs : List SerializedAccSpec) := accPtr i xs 2
abbrev ip (i : Ptr) (xs : List SerializedAccSpec) := accPtr i xs 3
abbrev dst (i : Ptr) (xs : List SerializedAccSpec) := accPtr i xs 4
abbrev system (i : Ptr) (xs : List SerializedAccSpec) := accPtr i xs 5
abbrev program (i : Ptr) (xs : List SerializedAccSpec) := OwnerPair.program i xs 8
abbrev issue (i : Ptr) (xs : List SerializedAccSpec) :=
  Register.position (payer i xs) (layout i xs) (margin i xs) (ip i xs) (dst i xs) (system i xs)
    (program i xs)

theorem route {s : SvmState} {i : Ptr} {xs : List SerializedAccSpec}
    (hv : ValidSerializedInput s i xs 8) (num : xs.length = 6)
    (im : OwnerImage.BytesAt s (OwnerPair.message i xs) ix) : Register.entry i s = issue i xs s := by
  have n : Input.numAccounts i s = .ok 6 s := by
    simp only [Input.numAccounts,rawLoadU64,hv.numAccsEq,num]
    rfl
  have parse := hv.parse6_valid (by omega)
  have ok : ∀ t, Owner.check true t = .ok () t := fun _ => rfl
  have head : s.readU64 (OwnerPair.message i xs) = 0xbd9db49dfce6034f :=
    (AccountImage.tagEq im (by decide) _).mpr rfl
  unfold OwnerPair.message at head
  simp only [Register.entry,Bind.bind,SolanaM.bind,n,parse,
    beq_self_eq_true,ite_true,ok,loadU64,rawLoadU64,UInt64.add_zero,head]
  unfold issue payer layout margin ip dst system program OwnerPair.program OwnerPair.message
  cases Register.position (accPtr i xs 0) (accPtr i xs 1) (accPtr i xs 2) (accPtr i xs 3)
    (accPtr i xs 4) (accPtr i xs 5) (afterAccsPtr i xs+8+8) s <;> rfl

end Program.RegisterPosition
