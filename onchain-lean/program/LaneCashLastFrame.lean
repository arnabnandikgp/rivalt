import LaneCashLast

namespace Program.LaneCashLastFrame
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open LaneCashWire (Accounts money)
open LaneCashPlan (Plan)
open CollectSequence (bind)
open LaneCashOutcome (record)
open LaneCashEvents (revision)
open LaneCashFields (funds)
open FundBuffer (Source)
open AccountView (dataPtr)
open LaneEndFinish (kept)
open LaneCashLast (Inputs)
variable {s t : SvmState} {ctx ip r b : Ptr} {a : Accounts} {plan : Plan} {loc : Bytes}
    {oldFrac : Ptr} {ma pos lane : Ptr}

theorem moved (h : Inputs s ma pos lane b a plan) (room : 592 < s.stackSp.toNat)
    (frame : OwnerScratch.Below s t t.stackSp) (depth : t.stackSp = s.stackSp-128) :
    Inputs t ma pos lane b a plan := by
  have level : t.stackSp.toNat+128 = s.stackSp.toNat := by
    rw [depth,u64_sub_toNat_noWrap (by change 128 ≤ _;omega),show (128:Ptr).toNat = 128 by rfl]
    omega
  have upper := h.move.layout.below
  have align := h.move.layout.aligned
  have low : t.stackSp.toNat ≤ s.stackSp.toNat := by omega
  exact ⟨⟨⟨by omega,by omega,by omega⟩,h.move.distinct,h.move.terms,h.move.rev,
    kept h.move.actor low frame,kept h.move.target low frame,kept h.move.marginData low frame,
    kept h.move.posData low frame⟩,by omega,kept h.fresh low frame,kept h.laneKey low frame,
    kept h.budget low frame,h.laneSize,h.budgetSize,h.linked,h.rev⟩

def adjustment (ctx ip r oldFrac : Ptr) : SolanaM Unit := do
  if (← loadU64 ip 149) != oldFrac then LaneCashPool.fraction ctx ip r oldFrac

structure SourceData (s : SvmState) (ctx r oldFrac : Ptr) (a : Accounts)
    (loc : Bytes) : Prop where
  prior : oldFrac.toNat = (money a).fraction
  size : loc.length = 27
  key : LaneCashEventKey.KeySource s ctx a.position.account.key
  recordData : Source s r (record a loc).data
  revisionOk : revision a < 2^64
  room : 592 < s.stackSp.toNat

theorem test (h : Inputs s ma pos lane b a plan)
    (data : SourceData s ctx r oldFrac a loc) :
    adjustment ctx (dataPtr pos) r oldFrac s =
      if plan.after.fraction = (money a).fraction then .ok () s
      else LaneCashPool.fraction ctx (dataPtr pos) r oldFrac s := by
  have im := h.move.posData.image
  have sz := LaneCashCopy.size h.move.terms.shape plan
  have word : (s.readU64 (dataPtr pos+149)).toNat = plan.after.fraction :=
    (read64 im 149 (by omega)).trans (funds h.move.terms).2
  rw [adjustment,bind (show loadU64 (dataPtr pos) 149 s = .ok (s.readU64 (dataPtr pos+149)) s by rfl)]
  simp only [bne_iff_ne,ne_eq,← UInt64.toNat_inj,word,data.prior]
  by_cases eq : plan.after.fraction = (money a).fraction
  · rw [ite_eq_right (by exact fun h => h eq),ite_eq_left eq];rfl
  · rw [ite_eq_left eq,ite_eq_right eq]

end Program.LaneCashLastFrame
