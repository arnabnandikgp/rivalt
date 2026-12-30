import LaneEndCarryTail

namespace Program.LaneEndStages
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open LaneEndWire
variable {s t u : SvmState} {ma lane pos : Raw}

open LaneEndCredit LaneEndField LaneEndFrame LaneEndCounter
variable {m p r prior f n atoms rest : Ptr} {row : Raw}
open LaneEndPrior LaneEndFunding LaneEndResidualWrites
open AccountView (dataPtr keyPtr)
open Governance FundBuffer LaneEndRule
variable {a : Ptr} {x : State} {paid : Ledger} {k : Bool}
open LaneEndCarry
variable {pid l b : Ptr}

def payIfDue (m p n pid atoms : Ptr) : SolanaM Unit := do
  if atoms > 0 then
    let q ← inputAddr (← LaneEndResidual.ledger p n (dataPtr m) pid) 76
    LaneEndPay.credit (dataPtr m) q atoms

def rowStep (m p r f n pid : Ptr) : SolanaM Unit := do
  let prior ← loadU64 r 76
  SolanaM.require ((← loadU64 r 84) == 0 && prior < 1000000000000) 6013
  payIfDue m p n pid (amount f prior)
  finalize m p r f prior n

def positive (m p f n pid : Ptr) : SolanaM Unit := do
  SolanaM.require ((← loadU16 (dataPtr m) 80) == 0) 6012
  let r ← inputAddr (← LaneEndResidual.residual p n (dataPtr m) pid) 100
  rowStep m p r f n pid

def release (m p n pid : Ptr) : SolanaM Unit := do
  SolanaM.require (n <= 64) 6011
  LaneEndResidual.validate p n 0
  let f ← loadU64 (dataPtr p) 149
  if f == 0 then
    SolanaM.require (n == 0) 6028
    return ()
  positive m p f n pid

theorem paymentBind (m p n pid atoms : Ptr) (next : Unit → SolanaM Unit) :
    (payIfDue m p n pid atoms >>= next) = (do
      if atoms > 0 then
        let q ← inputAddr (← LaneEndResidual.ledger p n (dataPtr m) pid) 76
        let a ← LaneEndPay.credit (dataPtr m) q atoms
        next a
      else next ()) := by
  unfold payIfDue
  by_cases yes : atoms > 0
  · simp only [ite_eq_left yes,GovernRole.assoc]
  · simp only [ite_eq_right yes,CreateInvoke.pureBind]

theorem parts (m p n pid : Ptr) : LaneEndPay.release m p n pid = release m p n pid := by
  simp only [LaneEndPay.release,release,positive,rowStep,finalize,update,count,remainder,LaneEndCarry.amount,small,
    GovernRole.assoc,paymentBind]
  rfl

def entry (input : Ptr) : SolanaM Unit := do
  let count ← Input.numAccounts input
  let (o,budget,reg,ma,lane,pos,ix,pid) ← Input.parse6 input
  SolanaM.require (ix.len >= 8) Err.invalidInstructionData
  let tag ← loadU64 ix.ptr 0
  let keep := tag == 0xecbaac749b9b49eb
  Owner.check (keep || tag == 0xff2fda96cf61de1f)
  LaneEndAccess.prepare o budget reg ma lane pos pid
  LaneEndZero.execute (dataPtr budget) ma lane pos (count-6) pid keep

theorem compose (input : Ptr) : LaneEnd.entry input = entry input := by
  have same (b m l p : Ptr) (k : Bool) := funext (fun s => LaneEndSteps.join s b m l p k)
  simp only [entry,LaneEndZero.execute,same]
  rfl

theorem priorStep (im : At s r 100 row) :
    (rowStep m p r f n pid >>= fun _ => LaneEndSteps.tail b m l p k) s =
    if read row.data 76 16 < unit then
      let prior := s.readU64 (r+76)
      (payIfDue m p n pid (LaneEndCarry.amount f prior) >>= fun _ =>
        LaneEndCarryTail.afterPayment b m l p r f prior n k) s
    else .err 6013 s := by
  have lo : loadU64 r 76 s = .ok (s.readU64 (r+76)) s := rfl
  have hi : loadU64 r 84 s = .ok (s.readU64 (r+84)) s := rfl
  simp only [rowStep,GovernRole.assoc,MakerClock.bind lo,MakerClock.bind hi]
  split
  · rename_i yes
    rw [(LaneEndPrior.valid im).1.mpr yes]
    rfl
  · rename_i no
    rw [Bool.eq_false_iff.mpr (mt (LaneEndPrior.valid im).1.mp no)]
    rfl

theorem skipPayment {atoms : Ptr} (zero : atoms.toNat = 0) :
    payIfDue m p n pid atoms s = .ok () s := by
  have notPos : ¬atoms > 0 := by
    change ¬(0:Ptr) < atoms
    rw [UInt64.lt_iff_toNat_lt,zero];omega
  rw [payIfDue,ite_eq_right notPos]
  rfl

theorem payment {atoms q : Ptr} (positive : 0 < atoms.toNat)
    (found : LaneEndResidual.ledger p n (dataPtr m) pid s = .ok q t)
    (pointer : inputAddr q 76 t = .ok l u) :
    payIfDue m p n pid atoms s = LaneEndPay.credit (dataPtr m) l atoms u := by
  have pos : atoms > 0 := UInt64.lt_iff_toNat_lt.mpr positive
  rw [payIfDue,ite_eq_left pos,MakerClock.bind found,MakerClock.bind pointer]

theorem released (bound : n ≤ 64) (valid : LaneEndResidual.validate p n 0 s = .ok () s)
    (frac : s.readU64 (dataPtr p+149) = f) (nz : f ≠ 0) :
    LaneEndPay.release m p n pid s =
      if s.readU16 (dataPtr m+80) = 0 then
        (do
          let r ← inputAddr (← LaneEndResidual.residual p n (dataPtr m) pid) 100
          rowStep m p r f n pid) s
      else .err 6012 s := by
  have top : SolanaM.require (n <= 64) 6011 s = .ok () s := by rw [decide_eq_true bound];rfl
  have readF : loadU64 (dataPtr p) 149 s = .ok f s := by
    rw [← frac];rfl
  have shard : loadU16 (dataPtr m) 80 s = .ok (s.readU16 (dataPtr m+80)) s := rfl
  rw [parts,release,MakerClock.bind top,MakerClock.bind valid,MakerClock.bind readF,
    ite_eq_right (mt beq_iff_eq.mp nz),positive,MakerClock.bind shard]
  split
  · rename_i yes
    rw [beq_iff_eq.mpr yes]
    rfl
  · rename_i no
    rw [Bool.eq_false_iff.mpr (mt beq_iff_eq.mp no)]
    rfl

theorem extraWithoutFraction (bound : n ≤ 64) (valid : LaneEndResidual.validate p n 0 s = .ok () s)
    (frac : s.readU64 (dataPtr p+149) = 0) (nz : n ≠ 0) :
    LaneEndPay.release m p n pid s = .err 6028 s := by
  have top : SolanaM.require (n <= 64) 6011 s = .ok () s := by rw [decide_eq_true bound];rfl
  have readF : loadU64 (dataPtr p) 149 s = .ok 0 s := by
    change SvmStep.ok (s.readU64 (dataPtr p+149)) s = _
    rw [frac]
  rw [parts,release,MakerClock.bind top,MakerClock.bind valid,MakerClock.bind readF,
    Bool.eq_false_iff.mpr (mt beq_iff_eq.mp nz)]
  rfl

end Program.LaneEndStages
