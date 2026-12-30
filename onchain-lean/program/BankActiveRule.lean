import BankActiveTrace

namespace Program.BankActiveRule
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage
open Governance GovernContract Creation
variable {e : Env} {m a : Raw} {i : UInt8} {r : ActivateAdmission.Rows}

/-! Declarative rules over the signed input. Each shard must have its
own market counter in the unordered set, with zero fills precisely for
zero accrued atoms. No condition requires the four counters writable. -/
def Counter (e : Env) (m a : Raw) (i : UInt8) :=
  Record e a [seed "fee_counter",asBytes m.account.key,[i]] 59 [15,201,31,208,152,158,108,30] ∧
    key a 11 = m.account.key ∧ byte a 10 = i ∧ word a 51 ≤ word a 43 ∧
    (word a 51 = 0 ↔ word a 43 = 0)

def Witnesses (e : Env) (m : Raw) (xs : List Raw) :=
  (xs.map (·.account.key)).Nodup ∧ xs.length = 4 ∧
  ∀ i, i < 4 → ∃ x ∈ xs, Counter e m x (UInt8.ofNat i)

def Backed (e : Env) (d m ins fees budget layout : Raw) :=
  let id := field m 42 4
  Record e ins [seed "ins",id] 92 [136,154,147,167,3,11,151,225] ∧
    key ins 10 = m.account.key ∧ 0 < word ins 76 ∧
    Record e fees [seed "fee",id,zeros 2] 69 [231,187,47,162,156,68,221,219] ∧
    key fees 10 = m.account.key ∧ read fees.data 42 2 = 0 ∧
    Record e budget [seed "exposure_cap",id,zeros 2] 76 [40,78,157,206,244,6,41,70] ∧
    key budget 10 = m.account.key ∧ 0 < word budget 60 ∧ word budget 60 ≤ word budget 42 ∧
    Record e layout [seed "risk_layout",field layout 42 4] 64 [251,42,132,124,43,216,240,214] ∧
    key layout 10 = d.account.key ∧ field layout 42 4 = id

def Authorized (e : Env) (r : ActivateAdmission.Rows) :=
  let id := field r.m 42 4
  Root e r.g r.p r.d ∧
    Record e r.m [seed "market",id] 83 [219,190,213,55,0,227,198,154] ∧ key r.m 10 = r.d.account.key ∧
    Record e r.st [seed "mstate",id] 51 [0,125,123,215,95,96,164,194] ∧ key r.st 10 = r.m.account.key ∧
    r.st.account.writable = true ∧
    Record e r.a [seed "risk_snap",field r.d 10 2,id] 243 [130,126,177,0,82,121,170,13] ∧
    key r.a 11 = r.d.account.key ∧ key r.a 43 = r.m.account.key ∧ field r.a 75 4 = id ∧
    byte r.a 242 ≤ 1 ∧ r.a.account.writable = true

def Admission (e : Env) (r : ActivateAdmission.Rows) :=
  Authorized e r ∧ Backed e r.d r.m r.ins r.fees r.budget r.layout ∧
    Witnesses e r.m [r.c0,r.c1,r.c2,r.c3]

theorem counter (e : Env) (m a : Raw) (i : UInt8) :
    Activation.counter e m a i = true ↔ Counter e m a i := by
  simp only [Activation.counter,Counter,Bool.and_eq_true,record_iff,beq_iff_eq,
    decide_eq_true_eq,and_assoc]
  by_cases fills : word a 51 = 0 <;> by_cases atoms : word a 43 = 0 <;> simp [fills,atoms]
  intros
  rw [beq_eq_false_iff_ne.mpr fills,beq_eq_false_iff_ne.mpr atoms]

theorem witnesses (e : Env) (m : Raw) (xs : List Raw) :
    Activation.counters e m xs = true ↔ Witnesses e m xs := by
  simp only [Activation.counterSet,Witnesses,counter]

theorem backed (e : Env) (d m ins fees budget layout : Raw) :
    Activation.reserves e d m ins fees budget layout = true ↔ Backed e d m ins fees budget layout := by
  simp only [Activation.reserves,Registry.layoutOK,Backed,Bool.and_eq_true,record_iff,beq_iff_eq,
    decide_eq_true_eq,and_assoc]

theorem authorized : ActivateAdmission.Authorized e r ↔ Authorized e r := by
  simp only [ActivateAdmission.Authorized,ObserveAccess.Authorized,Governance.market,Governance.state,
    Governance.risk,Authorized,Bool.and_eq_true,record_iff,beq_iff_eq,decide_eq_true_eq,and_assoc]
  rfl

theorem admission : ActivateAdmission.Allowed e r ↔ Admission e r := by
  simp only [ActivateAdmission.Allowed,Admission,authorized,backed,witnesses]

end Program.BankActiveRule
