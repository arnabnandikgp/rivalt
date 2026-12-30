import BankActiveRule

namespace Program.BankActivation
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage
open Governance OwnerEvents BankWire BankAuthority BankTable BankActivePost
variable {s t u v : SvmState} {p len : Ptr} {xs : List SerializedAccSpec}
    {e : Env} {keys : Nat → Key} {i j n : Nat}

/-! Contract for the schema-7 local-unified entry. The selector,
counter keys and expected revision are inputs. Success, rollback and
both post-state records are conclusions. -/
def Request (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr)
    (e : Env) (keys : Nat → Key) :=
  let ix := message s p xs len
  let r := rows s p xs
  let rev := UInt64.ofNat (read ix 8 8)
  16 ≤ len ∧ xs.length = 14 ∧ ix.take 8 = [170,194,140,123,123,228,130,24] ∧
    BankAlias.Distinct keys xs.length ∧ BankActiveRule.Admission e r ∧
    (byte r.st 50 = 0 ∨ byte r.st 50 = 3) ∧ word r.st 42 = rev ∧
    BankActivate.Current e.clock r.a rev ∧
    (word r.st 42).toNat+1 < 2^64 ∧ (word r.a 230).toNat+1 < 2^64

def Changed (s t : SvmState) (p : Ptr) (xs : List SerializedAccSpec) :=
  let st := row s p xs 4
  let a := row s p xs 5
  let next := (word st 42).toNat+1
  let seq := (word a 230).toNat+1
  (row t p xs 4).data = put st.data 42 (encode 8 next ++ [2]) ∧
    (row t p xs 5).data = put (put a.data 169 (encode 8 next)) 230 (encode 8 seq)

def Receipt (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr)
    (e : Env) (keys : Nat → Key) (step : SvmStep Unit) :=
  match step with
  | .err _ scratch => ¬ Request s p xs len e keys ∧ traceOf scratch = traceOf s ∧
      OwnerReceipt.visible s step = s
  | .ok _ t => Request s p xs len e keys ∧ BankRetain.Preserved s t p xs len writes ∧
      Changed s t p xs ∧ traceOf t = traceOf s

variable (h : BankActiveComplete.Runtime s p xs len e keys)
include h

theorem decision :
    (∃ t, Activate.entry p s = .ok () t) ↔ Request s p xs len e keys := by
  rw [← show GovernProof.Success (Activate.entry p s) = (∃ t, Activate.entry p s = .ok () t) from rfl,
      BankActiveComplete.decision h]
  simp only [BankActiveComplete.Rule,BankActivate.Rule,BankActiveRule.admission]
  rfl

theorem changed (ok : Activate.entry p s = .ok () t) : Changed s t p xs := by
  obtain ⟨_,wide,_⟩ := BankActiveFront.form h.serialized.wire ok
  obtain ⟨count,tag,shape⟩ := BankActiveRequired.required h.serialized h.room ok
  have bank := BankActiveComplete.accounts h wide count tag shape
  have link := BankActiveBank.linked bank (h.service wide count tag shape)
  obtain ⟨_,_,next,seq,one,two,st,a⟩ := BankActivePost.committed bank.bank.table link ok
  simp only [Changed,st,a,ActivateWrite.state,ActivateWrite.risk,write64,one,two,and_self]

theorem receipt : Receipt s p xs len e keys (Activate.entry p s) := by
  cases step : Activate.entry p s with
  | err code scratch =>
    refine ⟨?_,BankActiveTrace.refused h.serialized.wire step |>.1,rfl⟩
    intro valid
    obtain ⟨_,ok⟩ := (decision h).mpr valid
    rw [step] at ok
    contradiction
  | ok result t =>
    cases result
    obtain ⟨_,kept,quiet,_⟩ := BankActiveComplete.committed h step
    exact ⟨(decision h).mp ⟨_,step⟩,kept,changed h step,quiet⟩

theorem counters (ok : Activate.entry p s = .ok () t) :
    (word (row t p xs 4) 42).toNat = (word (row s p xs 4) 42).toNat+1 ∧
    byte (row t p xs 4) 50 = 2 ∧ word (row t p xs 5) 169 = word (row t p xs 4) 42 ∧
    (word (row t p xs 5) 230).toNat = (word (row s p xs 5) 230).toNat+1 ∧
    field (row t p xs 5) 181 49 = field (row s p xs 5) 181 49 ∧
    field (row t p xs 5) 238 5 = field (row s p xs 5) 238 5 := by
  obtain ⟨_,wide,_⟩ := BankActiveFront.form h.serialized.wire ok
  obtain ⟨count,tag,shape⟩ := BankActiveRequired.required h.serialized h.room ok
  have bank := BankActiveComplete.accounts h wide count tag shape
  have link := BankActiveBank.linked bank (h.service wide count tag shape)
  obtain ⟨one,status,_,rev,two,keep⟩ := BankActivePost.counters bank.bank.table link ok
  exact ⟨one,status,rev,two,keep _ _ (by decide) (by decide),keep _ _ (by decide) (by decide)⟩

end Program.BankActivation
