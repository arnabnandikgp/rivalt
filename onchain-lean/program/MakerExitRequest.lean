import MakerExitWrite

namespace Program.MakerExitRequest
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
open MakerExitRule (selector tag retire Free)

/- Both addresses use the ID stored on the registration. The check is
against the stored bump, including for an existing margin. -/
structure Env where
  clearing : Key
  address : List Bytes → Option Key

def idBytes (a : Raw) := (a.data.drop 10).take 4

def registrationSeeds (a : Raw) : List Bytes :=
  [[109,97,107,101,114],idBytes a,[byte a 9]]

def marginSeeds (signer reg m : Raw) : List Bytes :=
  [[109,97,114,103,105,110],Governance.asBytes signer.account.key,idBytes reg,[byte m 9]]

def bound (e : Env) (a : Raw) (size : Nat) (disc : Bytes) (seeds : List Bytes) :=
  a.account.writable && a.account.program == e.clearing &&
    a.data.length == size && a.data.take 8 == disc &&
    e.address seeds == some a.account.key && byte a 8 == 7

def marginTag : Bytes := [152,17,142,195,80,196,161,48]

def authorized (e : Env) (o r m : Raw) :=
  o.signer && bound e r 215 tag (registrationSeeds r) &&
    key r 78 == m.account.key && key r 46 == o.account.key && byte r 214 == 1 &&
    bound e m 1698 marginTag (marginSeeds o r m) && Wire.read m.data 150 4 ≤ 16 &&
    key m 42 == o.account.key && byte m 79 == 1 && byte m 82 == 0 && key m 10 == key r 14

def execute (e : Env) (ix : Bytes) (accounts : List Raw) : Option (List Raw) := do
  let [o,r,m] := accounts | none
  guard (ix.take 8 == selector && authorized e o r m)
  let (rr,mm) ← retire r m
  return [o,rr,mm]

variable {e : Env} {ix : Bytes} {o r m rr mm : Raw}

theorem admission :
    execute e ix [o,r,m] = some [o,rr,mm] ↔ ix.take 8 = selector ∧
      authorized e o r m ∧ retire r m = some (rr,mm) := by
  simp [execute,guard,Option.bind_eq_some_iff,and_assoc]

theorem refusal :
    execute e ix [o,r,m] = none ↔ ix.take 8 ≠ selector ∨ authorized e o r m = false ∨
      ¬Free m ∨ (word m 101).toNat+1 ≥ 2^64 ∨ (word r 206).toNat+1 ≥ 2^64 := by
  rw [← MakerExitRule.refusal]
  cases step : retire r m <;> simp [execute,guard,step] <;> grind

theorem limits (ok : authorized e o r m) :
    r.data.length = 215 ∧ m.data.length = 1698 ∧ Wire.read m.data 150 4 ≤ 16 := by
  simp only [authorized,bound,Bool.and_eq_true,beq_iff_eq,decide_eq_true_eq] at ok
  grind

theorem retired (ok : execute e ix [o,r,m] = some [o,rr,mm]) :
    MakerExitFields.Closed r m rr mm ∧
    (∀ env who a, authorized env who rr a = false) ∧
    (∀ env who a, authorized env who a mm = false) := by
  obtain ⟨_,auth,step⟩ := admission.mp ok
  obtain ⟨reg,margin,_⟩ := limits auth
  have dead := MakerExitFields.effect reg margin step
  refine ⟨dead,?_,?_⟩
  · intro env who a
    simp [authorized,dead.retired]
  · intro env who a
    simp [authorized,dead.disabled]

open MakerExitWrite (Effects close)
variable {s : SvmState} {pr pm : Ptr}

def Output (s : SvmState) (pr pm : Ptr) (e : Env) (ix : Bytes)
    (o r m : Raw) : SvmStep Unit → Prop
  | .err c t => execute e ix [o,r,m] = none ∧ (c = 6012 ∨ c = 6010) ∧ t = s
  | .ok _ t => ∃ rr mm, execute e ix [o,r,m] = some [o,rr,mm] ∧
      MakerExitFields.Closed r m rr mm ∧ Effects s t pr pm rr mm

theorem afterValidation (selected : ix.take 8 = selector) (auth : authorized e o r m)
    (a : BytesAt s pr r.data) (b : BytesAt s pm m.data)
    (apart : pr.toNat + 215 ≤ pm.toNat) :
    Output s pr pm e ix o r m (close pr pm s) := by
  obtain ⟨first,second,cap⟩ := limits auth
  have proof := MakerExitWrite.agrees a b first second apart cap
  cases result : close pr pm s with
  | err c t =>
    rw [result,MakerExitWrite.Matches] at proof
    exact ⟨refusal.mpr (.inr (.inr (MakerExitRule.refusal.mp proof.1))),proof.2⟩
  | ok v t =>
    rw [result,MakerExitWrite.Matches] at proof
    obtain ⟨rr,mm,step,dead,out⟩ := proof
    exact ⟨rr,mm,admission.mpr ⟨selected,auth,step⟩,dead,out⟩

end Program.MakerExitRequest
