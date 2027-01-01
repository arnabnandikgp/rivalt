import LaneCashFinalState
import MakerShapeRead

namespace Program.LaneCashSample
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open LaneCashWire (Accounts money terms)
open Governance (Env)
open CollectPoolLocator (Layout)
open LaneCashPriorState (Prior)
variable {s z : SvmState} {ctx ip r layout m j ix : Ptr} {a : Accounts} {rows : List Raw} {e : Env}
    {msg : Bytes} {D : Layout} {older : List Key} {env : FirmRule.Env}

structure Message (z : SvmState) (ix : Ptr) (msg : Bytes) : Prop where
  image : BytesAt z ix msg
  length : 33 ≤ msg.length
  high : 0x400000000 ≤ ix.toNat

def sample (ip ix : Ptr) (k : Ptr → Ptr → Bool → SolanaM Unit) : SolanaM Unit := do
  let prior ← loadU64 ip 149
  let n ← loadU64 ix 8
  let into := (← loadU8 ix 16) == 1
  k prior n into

def priorWord (a : Accounts) := UInt64.ofNat (money a).fraction
def amountWord (msg : Bytes) := UInt64.ofNat (terms msg).amount

theorem value (im : Message z ix msg) :
    (terms msg).amount = (amountWord msg).toNat := by
  have size := im.length
  have eq : (z.readU64 (ix+8)).toNat = (terms msg).amount := read64 im.image 8 (by omega)
  rw [amountWord,← eq,UInt64.ofNat_toNat]

theorem fraction (h : LaneCashChain.Input D z ctx m ip r layout j a rows env) :
    (priorWord a).toNat = (money a).fraction := by
  have len := h.orig.shape.position
  have eq : (z.readU64 (ip+149)).toNat = (money a).fraction := read64 h.orig.position 149 (by omega)
  rw [priorWord,← eq,UInt64.ofNat_toNat]

theorem loads (h : LaneCashChain.Input D z ctx m ip r layout j a rows env)
    (im : Message z ix msg) (prev : Prior D z s ctx ip a rows e older)
    (k : Ptr → Ptr → Bool → SolanaM Unit) :
    sample ip ix k s = k (priorWord a) (amountWord msg) (terms msg).into s := by
  have orig := (LaneCashPriorState.updated prev h.orig h.room h.data h.left).1
  have len := h.orig.shape.position
  have low := h.orig.below
  have high := h.orig.bounds.low
  have addr := im.high
  have size := im.length
  have data : BytesAt s ix msg := FundEvent.move im.image (fun j ge _ =>
    prev.keep j (by omega) (by unfold LaneCashOldFrame.Outside;omega))
  have p : s.readU64 (ip+149) = priorWord a := UInt64.toNat_inj.mp
    ((read64 orig.position 149 (by omega)).trans (fraction h).symm)
  have n : s.readU64 (ix+8) = amountWord msg := UInt64.toNat_inj.mp
    ((read64 data 8 (by omega)).trans (value im))
  have dir : (s.readU8 (ix+16)).toNat = read msg 16 1 := MakerShapeRead.byteAt data 16 (by omega)
  have into : (s.readU8 (ix+16) == 1) = (terms msg).into := by
    apply Bool.eq_iff_iff.mpr
    simp only [terms,beq_iff_eq,← UInt8.toNat_inj,dir]
    rfl
  change k (s.readU64 (ip+149)) (s.readU64 (ix+8)) (s.readU8 (ix+16) == 1) s = _
  rw [p,n,into]

end Program.LaneCashSample
