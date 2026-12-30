import CreateMarginStore

namespace Program.CreateMargin
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance CreateFresh CreateBank CreateSingle

/-! A margin is allocated before the domain record and mode checks.
Keep these late guards separate from the payer and System checks. -/

abbrev tag : Bytes := [19,155,72,104,164,192,3,68]
def ix (id : UInt32) (mode : UInt8) : Bytes := tag ++ CreateMarginStore.fields id mode
def seeds (a : Raw) (id : UInt32) :=
  [Creation.seed "margin",asBytes a.account.key,encode 4 id.toNat]
def initialized (e : Env) (a dom p : Raw) (id : UInt32) (mode b : UInt8) : Raw :=
  {p with account := {p.account with program := e.runtime.clearing},
          data := CreateMarginStore.bytes dom.account.key a.account.key id mode b}

theorem host (e : Env) (a dom p y out : Raw) (id : UInt32) (mode : UInt8) :
    Creation.dispatch e (ix id mode) [a,dom,p,y] = some [a,dom,out,y] ↔
      domain e dom ∧ Ready a p y 0 ∧ mode ≤ 1 ∧
      Creation.margin e a dom p id mode = some out := by
  have header : (ix id mode).take 8 = tag := rfl
  have n : (ix id mode).length = 13 := by simp [ix,tag,CreateMarginStore.fields,width]
  have code : UInt32.ofNat (Wire.read (ix id mode) 8 4) = id := by
    have take : ((ix id mode).drop 8).take 4 = encode 4 id.toNat := rfl
    rw [Wire.read,take,roundTrip _ _ id.toNat_lt,UInt32.ofNat_toNat]
  have m : UInt8.ofNat (Wire.read (ix id mode) 12 1) = mode := by
    have take : ((ix id mode).drop 12).take 1 = [mode] := rfl
    simp [Wire.read,take,decode]
  simp [Creation.dispatch,header,n,code,m,guard,Option.bind_eq_some_iff,Ready,tag,Creation.newMargin]
  constructor
  · rintro ⟨⟨r,d⟩,v,o,w,x,z,h⟩
    exact ⟨d,⟨r,w,o,z,x⟩,v,o,w,x,z,h⟩
  · rintro ⟨d,⟨r,_,_,_,_⟩,v,h⟩
    exact ⟨⟨r,d⟩,v,h⟩

abbrev buf (s : SvmState) := s.stackSp-160

def args (s : SvmState) (g msg : Ptr) :=
  let p := buf s
  let t := {s with stackSp := p}
  let u := OwnerScratch.pair (t.writeU64 (p+145) 0x6e696772616d) p 0 (p+145) 6
  let v := OwnerScratch.pair u p 16 (AccountView.keyPtr g) 32
  OwnerScratch.pair v p 32 (msg+8) 4

def setup (g d pid msg : Ptr) : SolanaM (Ptr × UInt8) := do
  let seeds ← stackAlloc 160
  storeU64 seeds 145 0x6e696772616d
  Owner.seed seeds 0 (seeds+145) 6
  Owner.seed seeds 16 (AccountView.keyPtr g) 32
  Owner.seed seeds 32 (msg+8) 4
  let b ← Create.find d pid seeds 3
  return (seeds,b)

theorem setupStep (s : SvmState) (g d pid msg : Ptr) :
    setup g d pid msg s = (Create.find d pid (buf s) 3 >>= fun b => pure (buf s,b)) (args s g msg) := by
  have alloc : stackAlloc 160 s = .ok (buf s) {s with stackSp := buf s} := rfl
  simp only [setup,Bind.bind,SolanaM.bind,alloc,Owner.seed,storeU64,rawStoreU64,
    args,OwnerScratch.pair]

def complete (g dom d pid msg : Ptr) (b : UInt8) : SolanaM Unit := do
  Create.domainRecord dom pid
  SolanaM.require ((← loadU8 msg 12) <= 1) 6006
  CreateMarginStore.save d (AccountView.keyPtr dom) (AccountView.keyPtr g) (msg+8) b

theorem parts (g dom d sys pid msg : Ptr) :
    Create.margin g dom d sys pid msg = (do
      Create.fresh g d sys
      let bs ← setup g d pid msg
      Create.invoke g d sys pid 1698 bs.1
      complete g dom d pid msg bs.2 : SolanaM Unit) := by
  simp only [setup,GovernRole.assoc,CreateInvoke.pureBind]
  rfl

theorem run {s : SvmState} {g d sys pid : Ptr} {a p y : Raw}
    (link : Linked s g d sys a p y 0) (dom msg : Ptr) (post : SvmState) :
    Create.margin g dom d sys pid msg s = .ok () post ↔
    ∃ b w, Opened s (args s g msg) w g d sys pid (buf s) 3 1698 b ∧
      complete g dom d pid msg b w = .ok () post := by
  rw [parts,bind_ok_iff,OwnerContext.one]
  simp only [fresh link,and_assoc,exists_and_left,exists_eq_left]
  simp only [bind_ok_iff,setupStep,pure_ok_iff,OwnerContext.one,Opened,fresh link]
  constructor
  · rintro ⟨ready,_,u,⟨b,t,ok,rfl,rfl⟩,w,call,last⟩
    exact ⟨b,w,⟨⟨ready,trivial⟩,_,ok,call⟩,last⟩
  · rintro ⟨b,w,⟨⟨ready,_⟩,t,ok,call⟩,last⟩
    exact ⟨ready,_,_,⟨b,t,ok,rfl,rfl⟩,w,call,last⟩

structure View (s : SvmState) (dom pid : Ptr) (e : Env) (a : Raw) : Prop where
  domain : GovernInput.Image s dom a
  size : a.data.length = 82
  id : Address.Stored s pid e.runtime.clearing
  room : 88 ≤ s.stackSp.toNat
  lookup : GovernCheck.Derives e a [[100,111,109,97,105,110],field a 10 2]
    (GovernLookup.domainResult s dom pid)

theorem checked {s : SvmState} {dom pid : Ptr} {e : Env} {a : Raw} (v : View s dom pid e a) :
    GovernCheck.Spec s (Create.domainRecord dom pid s) 88 (domain e a = true) := by
  have first (t : SvmState) := GovernInput.record (e := e) (t := t) v.domain v.id 82
    0x1b7329923fe7bfa7 v.size (by rw [v.size];decide)
  have second := GovernLookup.domain v.domain v.room v.lookup
  have eq : Create.domainRecord dom pid =
      (Govern.record dom pid 82 0x1b7329923fe7bfa7 >>= fun _ => GovernLookup.domainKey dom pid) := rfl
  rw [eq]
  apply GovernCheck.change (GovernCheck.before first second)
  simp only [domain,GovernContract.record_iff,GovernContract.Record,GovernInput.Header,and_assoc]
  rfl

abbrev payer (i : Ptr) (xs : List SerializedAccSpec) := accPtr i xs 0
abbrev domainPtr (i : Ptr) (xs : List SerializedAccSpec) := accPtr i xs 1
abbrev dst (i : Ptr) (xs : List SerializedAccSpec) := accPtr i xs 2
abbrev system (i : Ptr) (xs : List SerializedAccSpec) := accPtr i xs 3
abbrev program (i : Ptr) (xs : List SerializedAccSpec) := OwnerPair.program i xs 13
abbrev message := OwnerPair.message
abbrev issue (i : Ptr) (xs : List SerializedAccSpec) :=
  Create.margin (payer i xs) (domainPtr i xs) (dst i xs) (system i xs) (program i xs) (message i xs)

theorem route {s : SvmState} {i : Ptr} {xs : List SerializedAccSpec}
    (hv : ValidSerializedInput s i xs 13) (count : xs.length = 4)
    (selector : s.readU64 (message i xs) = 0x4403c0a468489b13) :
    Create.entry i s = issue i xs s := by
  have num : Input.numAccounts i s = .ok 4 s := by
    simp only [Input.numAccounts,rawLoadU64,hv.numAccsEq,count]
    rfl
  have parse := hv.parse4_valid (by omega)
  have ok : ∀ t, Owner.check true t = .ok () t := fun _ => rfl
  unfold message OwnerPair.message at selector
  simp only [Create.entry,Bind.bind,SolanaM.bind,num,parse,
    show ((4:UInt64) == 9) = false by decide,show ((4:UInt64) == 3) = false by decide,
    Bool.false_eq_true,ite_false,beq_self_eq_true,ite_true,ok,loadU64,rawLoadU64,UInt64.add_zero,selector]
  unfold issue payer domainPtr dst system program message OwnerPair.program OwnerPair.message
  cases Create.margin (accPtr i xs 0) (accPtr i xs 1) (accPtr i xs 2) (accPtr i xs 3)
    (afterAccsPtr i xs+8+13) (afterAccsPtr i xs+8) s <;> rfl

end Program.CreateMargin
