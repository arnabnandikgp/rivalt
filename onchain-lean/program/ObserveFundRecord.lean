import ObserveTerms
import CreateSettle

namespace Program.ObserveFundRecord
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage StoreImage CreateBank CreateSingle

/-! Funding setup creates two distinct System accounts before it
validates the maker list. Each starts with its market key and a zero tail. -/

def space (acc : Bool) : Ptr := if acc then 150 else 283
def disc (acc : Bool) : Ptr := if acc then 0x16d484f8fa36ccfb else 0x70b07353a75d9d9c
def seeds (m : Raw) (acc : Bool) :=
  [Creation.seed (if acc then "fund_acc" else "fund"),field m 42 4]
def header (m : Raw) (b : UInt8) (acc : Bool) :=
  encode 8 (disc acc).toNat ++ [7,b] ++ asBytes m.account.key
def record (m : Raw) (b : UInt8) (acc : Bool) :=
  header m b acc ++ Creation.zeros ((space acc).toNat-42)

theorem widthHeader (m : Raw) (b : UInt8) (acc : Bool) :
    (header m b acc).length = 42 := by simp [header,asBytes,width]

theorem room (acc : Bool) : 42 ≤ (space acc).toNat := by cases acc <;> decide

theorem size (m : Raw) (b : UInt8) (acc : Bool) :
    (record m b acc).length = (space acc).toNat := by
  rw [record,List.length_append,widthHeader,Creation.zeros,List.length_replicate,
    Nat.add_sub_of_le (room acc)]

def save (d m : Ptr) (b : UInt8) (acc : Bool) : SolanaM Unit := do
  Create.init d (disc acc) b
  memcpy (AccountView.dataPtr d+10) (AccountView.keyPtr m) 32

theorem written {w : SvmState} {d mp : Ptr} {m : Raw} {acc : Bool}
    (zero : BytesAt w (AccountView.dataPtr d) (Creation.zeros (space acc).toNat))
    (key : BytesAt w (AccountView.keyPtr mp) (asBytes m.account.key))
    (sep : (AccountView.keyPtr mp).toNat+32 ≤ (AccountView.dataPtr d).toNat) (b : UInt8) :
    ∃ post, save d mp b acc w = .ok () post ∧ Updated w post (AccountView.dataPtr d) (record m b acc) ∧
      post.rent = w.rent := by
  have n : (Creation.zeros (space acc).toNat).length = (space acc).toNat := List.length_replicate
  have big := room acc
  have enough : 10 ≤ (Creation.zeros (space acc).toNat).length := by omega
  have init := CreateMarginStore.start zero enough (disc acc) b
  have step := (CreateStore.init zero enough (disc acc) b).1
  have len : (asBytes m.account.key).length = 32 := width ..
  obtain ⟨op,h⟩ := CreateMarginStore.append init key 10 32 (by simp [width]) len (by decide)
    (by rw [n];exact big) (.inr (by rw [len];exact sep))
  have out := h.2
  change Updated _ _ _ (header m b acc ++ (Creation.zeros (space acc).toNat).drop
    (header m b acc).length) at out
  rw [widthHeader,Creation.zeros,List.drop_replicate] at out
  refine ⟨_,?_,out,rfl⟩
  simp only [save,Bind.bind,SolanaM.bind,step,op]

abbrev buf (s : SvmState) := s.stackSp-160
def args (s : SvmState) (m : Ptr) (acc : Bool) :=
  let p := buf s
  let t := {s with stackSp := p}
  let u := OwnerScratch.pair (t.writeU64 (p+145) 0x6363615f646e7566) p 0 (p+145) (if acc then 8 else 4)
  OwnerScratch.pair u p 16 (AccountView.dataPtr m+42) 4

def setup (m d pid : Ptr) (acc : Bool) : SolanaM (Ptr × UInt8) := do
  let p ← stackAlloc 160
  storeU64 p 145 0x6363615f646e7566
  Owner.seed p 0 (p+145) (if acc then 8 else 4)
  Owner.seed p 16 (AccountView.dataPtr m+42) 4
  let b ← Create.find d pid p 2
  return (p,b)

theorem setupStep (s : SvmState) (m d pid : Ptr) (acc : Bool) :
    setup m d pid acc s = (Create.find d pid (buf s) 2 >>= fun b => pure (buf s,b)) (args s m acc) := by
  have alloc : stackAlloc 160 s = .ok (buf s) {s with stackSp := buf s} := rfl
  simp only [setup,Bind.bind,SolanaM.bind,alloc,Owner.seed,storeU64,rawStoreU64,args,OwnerScratch.pair]

theorem parts (g m d sys pid : Ptr) (acc : Bool) :
    Observe.createFund g m d sys pid acc = (do
      Create.fresh g d sys
      let bs ← setup m d pid acc
      Create.invoke g d sys pid (space acc) bs.1
      save d m bs.2 acc : SolanaM Unit) := by
  cases acc <;> simp only [Observe.createFund,setup,save,GovernRole.assoc,CreateInvoke.pureBind,
    Bool.false_eq_true,ite_false,ite_true] <;> rfl

abbrev Open (s w : SvmState) (g mp d sys pid : Ptr) (acc : Bool) (b : UInt8) :=
  Opened s (args s mp acc) w g d sys pid (buf s) 2 (space acc) b

structure Context (s : SvmState) (g mp d sys pid : Ptr) (e : Env) (o m a y : Raw) (acc : Bool) : Prop where
  mapping : Mapping s (args s mp acc) g d sys pid (buf s) 2 (space acc) e o a y (seeds m acc)
  key : ∀ w b, Open s w g mp d sys pid acc b →
    BytesAt w (AccountView.keyPtr mp) (asBytes m.account.key)
  sep : (AccountView.keyPtr mp).toNat+32 ≤ (AccountView.dataPtr d).toNat
  payer : (g+ABI.accLamportsOffset).toNat+8 ≤ (AccountView.dataPtr d).toNat
  dest : (d+ABI.accLamportsOffset).toNat+8 ≤ (AccountView.dataPtr d).toNat
  schedule : ∀ w b, Open s w g mp d sys pid acc b → w.rent = s.rent

structure Created (s post : SvmState) (g d pid : Ptr) (e : Env) (o m a y : Raw)
    (acc : Bool) (b : UInt8) : Prop where
  allowed : Permitted s g (space acc) e o a y (seeds m acc) b
  debit : funds post g = funds s g - cost s (space acc)
  credit : funds post d = cost s (space acc)
  rent : post.rent = s.rent
  written : ∃ w, Allocated w g d pid (space acc) o.account.key e.runtime.clearing
    (funds s g) (cost s (space acc)) ∧ Updated w post (AccountView.dataPtr d) (record m b acc)

variable {s : SvmState} {g mp d sys pid : Ptr} {e : Env} {o m a y : Raw} {acc : Bool}

theorem run (h : Context s g mp d sys pid e o m a y acc) (post : SvmState) :
    Observe.createFund g mp d sys pid acc s = .ok () post ↔
    ∃ b w, Open s w g mp d sys pid acc b ∧ save d mp b acc w = .ok () post := by
  rw [parts,bind_ok_iff,OwnerContext.one]
  simp only [bind_ok_iff,setupStep,pure_ok_iff,OwnerContext.one,Open,Opened]
  constructor
  · rintro ⟨u,start,_,_,⟨b,v,lookup,rfl,rfl⟩,w,call,last⟩
    have same := ((CreateFresh.fresh h.mapping.input).mp start).2
    subst u
    exact ⟨b,w,⟨start,_,lookup,call⟩,last⟩
  · rintro ⟨b,w,⟨start,v,lookup,call⟩,last⟩
    exact ⟨s,start,_,_,⟨b,v,lookup,rfl,rfl⟩,w,call,last⟩

theorem build (h : Context s g mp d sys pid e o m a y acc)
    {b : UInt8} {w : SvmState} (op : Open s w g mp d sys pid acc b) :
    ∃ post, save d mp b acc w = .ok () post ∧ Created s post g d pid e o m a y acc b := by
  obtain ⟨per,alloc⟩ := allocation h.mapping op
  obtain ⟨post,ok,out,schedule⟩ := written (m := m) alloc.zero (h.key w b op) h.sep b
  exact ⟨post,ok,per,(CreateSettle.unchanged out _ h.payer).trans alloc.debit,
    (CreateSettle.unchanged out _ h.dest).trans alloc.credit,schedule.trans (h.schedule w b op),
    w,alloc,out⟩

theorem created (h : Context s g mp d sys pid e o m a y acc)
    {post : SvmState} (ok : Observe.createFund g mp d sys pid acc s = .ok () post) :
    ∃ b, Created s post g d pid e o m a y acc b := by
  obtain ⟨b,w,op,last⟩ := (run h post).mp ok
  obtain ⟨z,save,done⟩ := build h op
  rw [save] at last
  cases last
  exact ⟨b,done⟩

theorem funded (h : Context s g mp d sys pid e o m a y acc)
    {b : UInt8} (per : Permitted s g (space acc) e o a y (seeds m acc) b) :
    ∃ post, Observe.createFund g mp d sys pid acc s = .ok () post ∧
      Created s post g d pid e o m a y acc b := by
  obtain ⟨w,op⟩ := (admissible h.mapping).mpr per
  obtain ⟨post,ok,done⟩ := build h op
  exact ⟨post,(run h post).mpr ⟨b,w,op,ok⟩,done⟩

end Program.ObserveFundRecord
