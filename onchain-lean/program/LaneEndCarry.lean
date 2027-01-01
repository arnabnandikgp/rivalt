import LaneEndZero

namespace Program.LaneEndCarry
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open LaneEndWire
variable {s t u : SvmState} {ma lane pos : Raw}

open LaneEndCredit LaneEndField LaneEndFrame LaneEndCounter
variable {m p r prior f n atoms rest : Ptr} {row : Raw}
open LaneEndPrior LaneEndFunding LaneEndResidualWrites
open AccountView (dataPtr keyPtr)
open Governance FundBuffer LaneEndRule
variable {a : Ptr} {x : State} {paid : Ledger} {k : Bool}

def small (f prior : Ptr) := f % 1000000000000 + prior
def amount (f prior : Ptr) := f / 1000000000000 + small f prior / 1000000000000
def remainder (f prior : Ptr) := small f prior % 1000000000000
def count (n atoms : Ptr) := n == (if atoms == 0 then 1 else 3)

def finalize (m p r f prior n : Ptr) : SolanaM Unit := do
  update (dataPtr p) r (remainder f prior)
  SolanaM.require (count n (amount f prior)) 6028
  LaneEndPay.logRelease m p r f prior (amount f prior)

def result (x : State) (k : Bool) (paid : Ledger) :=
  changed x k (LaneEndMoney.changed x.money paid)

structure Terms (row : Raw) (x : State) (f prior : Ptr) : Prop where
  nonzero : x.money.fraction ≠ 0
  frac : f.toNat = x.money.fraction
  old : prior.toNat = x.money.prior
  saved : read row.data 76 16 = x.money.prior
  seq : read row.data 92 8 = x.money.residualSeq
  valid : x.money.prior < unit

variable (tms : Terms row x f prior)
include tms

theorem calculated :
    (amount f prior).toNat = LaneEndMoney.credit x.money ∧
    (remainder f prior).toNat = (result x k paid).money.prior ∧
    (result x k paid).money.residualSeq = read row.data 92 8+1 := by
  have h := LaneEndArithmetic.splitWord prior f (tms.old ▸ tms.valid)
  have nz : f.toNat ≠ 0 := tms.frac ▸ tms.nonzero
  simp only [result,changed,LaneEndMoney.changed,LaneEndMoney.credit,LaneEndMoney.rest,
    ite_eq_right nz,← tms.old,← tms.frac,tms.seq]
  exact ⟨h.1,h.2.1,trivial⟩

theorem length (n : Ptr) :
    count n (amount f prior) = true ↔
      n.toNat = (if LaneEndMoney.credit x.money = 0 then 1 else 3) := by
  have amountEq := (calculated (k:=false) (paid:=x.money.ledger) tms).1
  have z : (amount f prior == 0) = true ↔ LaneEndMoney.credit x.money = 0 := by
    rw [beq_iff_eq,← UInt64.toNat_inj,amountEq,UInt64.toNat_zero]
  rw [count,beq_iff_eq,← UInt64.toNat_inj]
  simp only [z]
  split <;> rfl

theorem event (ms : ma.data.length = 1698) (sz : row.data.length = 100) (yes : fits row 92) (k : Bool) (paid : Ledger) :
    LaneEndReleaseEvent.payload (credited ma x.money) pos (output row (remainder f prior).toNat)
        f prior (amount f prior) = LaneEndEvents.residual ma pos x (result x k paid) := by
  obtain ⟨value,keep,step⟩ := calculated (k:=k) (paid:=paid) tms
  obtain ⟨len,lo,seq⟩ := fields sz yes (remainder f prior)
  rw [LaneEndReleaseEvent.matchesHost (x:=x) (y:=result x k paid) len tms.frac tms.old value
    (lo.trans keep) (seq.trans step.symm)]
  have a : (credited ma x.money).data.length = 1698 := by rw [credited,LaneEndField.len (by omega),ms]
  have same (i : Nat) (endAt : i+32 ≤ 83) :
      field (credited ma x.money) i 32 = field ma i 32 :=
    LaneEndBudgetFields.sliceEq (by omega) (by omega) (LaneEndField.same (by omega) (.inl endAt))
  rw [LaneEndEvents.residual,LaneEndEvents.residual,same 10 (by decide),same 42 (by decide)]
  rfl

end Program.LaneEndCarry
