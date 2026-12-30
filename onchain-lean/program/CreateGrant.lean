import CreateGrantStore

namespace Program.CreateGrant
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance CreateFresh CreateBank CreateSingle CreateGrantClock

/-! A grant is scoped to the domain, market, tag and holder. The
wire expiry is interpreted as a signed 64-bit number. -/

abbrev selector : Bytes := [218,234,128,15,82,33,236,253]
def ix (role : UInt8) (holder : Key) (exp : UInt64) : Bytes :=
  selector ++ [role] ++ asBytes holder ++ encode 8 exp.toNat
def seeds (d m : Raw) (role : UInt8) (holder : Key) :=
  [Creation.seed "role",field d 10 2,field m 42 4,[role],asBytes holder]
def initialized (e : Env) (d m p : Raw) (role : UInt8) (holder : Key) (exp : UInt64) (b : UInt8) :=
  {p with account := {p.account with program := e.runtime.clearing},
          data := CreateGrantStore.record d.account.key holder (field m 42 4) role b exp}

theorem host (e : Env) (a c d m p y out : Raw) (role : UInt8) (holder : Key) (exp : UInt64) :
    Creation.dispatch e (ix role holder exp) [a,c,d,m,p,y] = some [a,c,d,m,out,y] ↔
      GovernContract.Root e a c d ∧ Governance.market e d m ∧ Ready a p y 0 ∧
      eligible role holder exp e.clock.time ∧
      ∃ b, e.derive (seeds d m role holder) = some (p.account.key,b) ∧
        out = initialized e d m p role holder exp b := by
  have head : (ix role holder exp).take 8 = selector := rfl
  have n : (ix role holder exp).length = 49 := by simp [ix,selector,asBytes,width]
  have one : UInt8.ofNat (Wire.read (ix role holder exp) 8 1) = role := by
    have eq : ((ix role holder exp).drop 8).take 1 = [role] := rfl
    rw [Wire.read,eq]
    simp [decode]
  have two : BitVec.ofNat 256 (Wire.read (ix role holder exp) 9 32) = holder := by
    have eq : ((ix role holder exp).drop 9).take 32 = asBytes holder := rfl
    rw [Wire.read,eq,asBytes,roundTrip _ _ holder.isLt,BitVec.ofNat_toNat]
    simp
  have three : RiskWire.signed (ix role holder exp) 41 8 = exp.toBitVec.toInt := by
    have eq : ((ix role holder exp).drop 41).take 8 = encode 8 exp.toNat := rfl
    exact (OwnerDelegate.signedRead (by rw [Wire.read,eq,roundTrip _ _ exp.toNat_lt])).symm
  have bits : (exp.toBitVec.toInt % 18446744073709551616).toNat = exp.toNat := (GovernRenew.bits exp).1
  rw [← GovernContract.root_iff]
  simp [Creation.dispatch,head,n,one,two,three,Creation.grant,guard,Option.bind_eq_some_iff,
    Creation.init_iff,Ready,initialized,CreateGrantStore.record,seeds,selector,eligible,bits]
  constructor
  · rintro ⟨⟨r,g,d⟩,m,k,o,w,x,z,h⟩
    exact ⟨⟨g,d⟩,m,⟨r,w,o,z,x⟩,k,h⟩
  · rintro ⟨⟨g,d⟩,m,⟨r,w,o,z,x⟩,k,h⟩
    exact ⟨⟨r,g,d⟩,m,k,o,w,x,z,h⟩

abbrev buf (s : SvmState) := s.stackSp-160

def args (s : SvmState) (dom m msg : Ptr) :=
  let p := buf s
  let t := {s with stackSp := p}
  let u := OwnerScratch.pair (t.writeU32 (p+145) 0x656c6f72) p 0 (p+145) 4
  let u := OwnerScratch.pair u p 16 (AccountView.dataPtr dom+10) 2
  let u := OwnerScratch.pair u p 32 (AccountView.dataPtr m+42) 4
  let u := OwnerScratch.pair u p 48 (msg+8) 1
  OwnerScratch.pair u p 64 (msg+9) 32

def setup (dom m d pid msg : Ptr) : SolanaM (Ptr × UInt8) := do
  let seeds ← stackAlloc 160
  storeU32 seeds 145 0x656c6f72
  Owner.seed seeds 0 (seeds+145) 4
  Owner.seed seeds 16 (AccountView.dataPtr dom+10) 2
  Owner.seed seeds 32 (AccountView.dataPtr m+42) 4
  Owner.seed seeds 48 (msg+8) 1
  Owner.seed seeds 64 (msg+9) 32
  let b ← Create.find d pid seeds 5
  return (seeds,b)

theorem setupStep (s : SvmState) (dom m d pid msg : Ptr) :
    setup dom m d pid msg s = (Create.find d pid (buf s) 5 >>= fun b => pure (buf s,b)) (args s dom m msg) := by
  have alloc : stackAlloc 160 s = .ok (buf s) {s with stackSp := buf s} := rfl
  simp only [setup,Bind.bind,SolanaM.bind,alloc,Owner.seed,storeU32,rawStoreU32,storeU64,rawStoreU64,
    args,OwnerScratch.pair]

def belongs (dom m pid : Ptr) : SolanaM Unit := do
  Create.marketRecord m pid
  requireKeyEq (AccountView.dataPtr m+10) (AccountView.keyPtr dom)

theorem marketCheck {s : SvmState} {dom m pid : Ptr} {e : Env} {d r : Raw}
    (listed : CreateLayoutGuard.Market s m pid e r)
    (domain : Address.Stored s (AccountView.keyPtr dom) d.account.key) :
    GovernCheck.Spec s (belongs dom m pid s) 88 (Governance.market e d r = true) := by
  let rest := requireKeyEq (AccountView.dataPtr m+10) (AccountView.keyPtr dom)
  have last (t : SvmState) (_ : Create.marketRecord m pid s = .ok () t)
      (frame : GovernInput.Frame s t 88) : GovernCheck.Spec t (rest t) 0 (key r 10 = d.account.key) := by
    apply GovernCheck.asSpec
    intro u
    unfold rest
    rw [requireKeyEq_ok_iff]
    exact and_congr (GovernInput.linked (GovernInput.after listed.info frame)
      (GovernInput.keyAfter domain frame) 10 (by rw [listed.size];decide)) Iff.rfl
  apply GovernCheck.change (GovernCheck.combine (CreateLayoutGuard.listed listed) last)
  simp only [Governance.market,Bool.and_eq_true,beq_iff_eq]
  rfl

def complete (dom m d msg : Ptr) (b : UInt8) : SolanaM Unit := do
  let args ← validate msg
  CreateGrantStore.save d (AccountView.keyPtr dom) (msg+9) (AccountView.dataPtr m+42) args.1 b args.2

theorem parts (g dom m d sys pid msg : Ptr) :
    Create.grant g dom m d sys pid msg = (do
      Create.fresh g d sys
      belongs dom m pid
      let bs ← setup dom m d pid msg
      Create.invoke g d sys pid 88 bs.1
      complete dom m d msg bs.2 : SolanaM Unit) := by
  simp only [belongs,setup,complete,validate,GovernRole.assoc,CreateInvoke.pureBind]
  rfl

abbrev payer (i : Ptr) (xs : List SerializedAccSpec) := accPtr i xs 0
abbrev cfg (i : Ptr) (xs : List SerializedAccSpec) := accPtr i xs 1
abbrev domainPtr (i : Ptr) (xs : List SerializedAccSpec) := accPtr i xs 2
abbrev marketPtr (i : Ptr) (xs : List SerializedAccSpec) := accPtr i xs 3
abbrev dst (i : Ptr) (xs : List SerializedAccSpec) := accPtr i xs 4
abbrev system (i : Ptr) (xs : List SerializedAccSpec) := accPtr i xs 5
abbrev program (i : Ptr) (xs : List SerializedAccSpec) := OwnerPair.program i xs 49
abbrev message := OwnerPair.message
abbrev root (i : Ptr) (xs : List SerializedAccSpec) := GovernRoute.root i xs 49
abbrev listedMarket (i : Ptr) (xs : List SerializedAccSpec) :=
  belongs (domainPtr i xs) (marketPtr i xs) (program i xs)
abbrev issue (i : Ptr) (xs : List SerializedAccSpec) :=
  Create.grant (payer i xs) (domainPtr i xs) (marketPtr i xs) (dst i xs) (system i xs)
    (program i xs) (message i xs)

theorem route {s : SvmState} {i : Ptr} {xs : List SerializedAccSpec}
    (hv : ValidSerializedInput s i xs 49) (count : xs.length = 6)
    (head : s.readU64 (message i xs) = 0xfdec21520f80eada) :
    Create.entry i s = (root i xs >>= fun _ => issue i xs) s := by
  have num : Input.numAccounts i s = .ok 6 s := by
    simp only [Input.numAccounts,rawLoadU64,hv.numAccsEq,count]
    rfl
  have parse := hv.parse6_valid (by omega)
  have ok : ∀ t, Owner.check true t = .ok () t := fun _ => rfl
  unfold message OwnerPair.message at head
  simp only [Create.entry,Bind.bind,SolanaM.bind,num,parse,
    show ((6:UInt64) == 9) = false by decide,show ((6:UInt64) == 3) = false by decide,
    show ((6:UInt64) == 4) = false by decide,show ((49:UInt64) == 13) = false by decide,
    Bool.false_eq_true,ite_false,beq_self_eq_true,ite_true,ok,loadU64,rawLoadU64,UInt64.add_zero,head]
  unfold root GovernRoute.root issue payer domainPtr marketPtr dst system program message
    OwnerPair.program OwnerPair.message
  cases Govern.authority (accPtr i xs 0) (accPtr i xs 1) (accPtr i xs 2) (afterAccsPtr i xs+8+49) s with
  | err => rfl
  | ok _ t =>
    simp only
    cases Create.grant (accPtr i xs 0) (accPtr i xs 2) (accPtr i xs 3) (accPtr i xs 4)
      (accPtr i xs 5) (afterAccsPtr i xs+8+49) (afterAccsPtr i xs+8) t <;> rfl

theorem run {t : SvmState} {g d sys pid : Ptr} {a p y : Raw}
    (link : CreateFresh.Linked t g d sys a p y 0) (dom m msg : Ptr) (post : SvmState) :
    Create.grant g dom m d sys pid msg t = .ok () post ↔
    ∃ u b w, belongs dom m pid t = .ok () u ∧ Opened t (args u dom m msg) w g d sys pid (buf u) 5 88 b ∧
      complete dom m d msg b w = .ok () post := by
  rw [parts,bind_ok_iff,OwnerContext.one]
  conv => lhs; simp only [fresh link,and_assoc,exists_and_left,exists_eq_left]
  simp only [bind_ok_iff,setupStep,pure_ok_iff,OwnerContext.one,Opened,fresh link]
  constructor
  · rintro ⟨ready,u,check,_,v,⟨b,z,ok,rfl,rfl⟩,w,call,last⟩
    exact ⟨u,b,w,check,⟨⟨ready,trivial⟩,_,ok,call⟩,last⟩
  · rintro ⟨u,b,w,check,⟨⟨ready,_⟩,v,ok,call⟩,last⟩
    exact ⟨ready,u,check,_,_,⟨b,v,ok,rfl,rfl⟩,w,call,last⟩

end Program.CreateGrant
