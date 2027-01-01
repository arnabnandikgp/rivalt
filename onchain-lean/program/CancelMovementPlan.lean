import CancelMovementMember

namespace Program.CancelMovementPlan
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open PlacementMemberDecision (kind Built)
open PlacementMemberSource (Source)
open TickMemberRead (orders)
open Venue.Release (leg)
open PlacementSite (Data origin site shard)
open BankReleaseMark (Mark)
open CollectSequence (bind refused)
variable {s t u v : SvmState} {ctx a l r held dest : Ptr} {ip rec layout : Raw}
open CancelMovementSlot (count changed preserved)
open CancelMovement (prepare plan select check)
open CancelMovementBranch (target)
open PlacementMemberWidth (Eligible)
open TickMemberImage (Image)
open TickMemberTag (tag)
open CancelMovementMember (Prepared admitted idleBytes)
open PlacementBefore (cost)
open PlacementMemberKeep (Local)
open CollectView (View)
variable {extra : List Raw} {prior : List Key}

def capacity (s : SvmState) (r : Ptr) := s.readU64 (r+108) ≠ 0xffffffffffffffff

def page (ctx r : Ptr) : SolanaM Unit := do
  let ptr ← Tick.page ctx r (ctx+240)
  storeU64 ctx 416 ptr

def lookup (ctx r : Ptr) (ip : Raw) : SolanaM Unit :=
  if kind ip = 1 then page ctx r else pure ()

theorem checkRun (s : SvmState) (r : Ptr) :
    check r s = if s.readU64 (r+108) = 0xffffffffffffffff then .err 6010 s else .ok () s :=
  TickAfter.revision s r

theorem signal (s : SvmState) (ctx r : Ptr) (ip : Raw) :
    select ctx r (kind ip == 1) s = (lookup ctx r ip >>= fun _ => check r) s := by
  by_cases active : kind ip = 1
  · rw [lookup,ite_eq_left active,active]
    simp only [select,page,beq_self_eq_true,ite_true,GovernRole.assoc]
  · rw [lookup,ite_eq_right active,Bool.eq_false_iff.mpr (mt beq_iff_eq.mp active)]
    rfl

theorem selectRun (prep : prepare ctx a l s = .ok () t)
    (out : Prepared s t ctx a l ip layout) :
    plan ctx r a l s = (lookup ctx r ip >>= fun _ => check r) t := by
  rw [plan,bind prep,bind (show loadU8 (ctx+240) 0 t = .ok (kind ip) t by
    simp only [loadU8,rawLoadU8,UInt64.add_zero,out.index]),signal]

theorem visited :
    page ctx r t = .ok () u ↔ ∃ ptr v, Tick.page ctx r (ctx+240) t = .ok ptr v ∧
      u = v.writeU64 (ctx+416) ptr := by
  simp only [page,bind_ok_iff,storeU64,rawStoreU64,SvmStep.ok.injEq]
  grind

variable (h : Source s ctx a ip) (scale : s.readU64 (l+46) = word layout 46)
include h scale

theorem result :
    plan ctx r a l s = .ok () u ↔
      ∃ t, prepare ctx a l s = .ok () t ∧ Prepared s t ctx a l ip layout ∧
        lookup ctx r ip t = .ok () u ∧ capacity u r := by
  cases call : prepare ctx a l s with
  | err code t =>
    rw [plan,refused call]
    simp
  | ok x t =>
    cases x
    have out := CancelMovementMember.prepared h scale call
    rw [selectRun call out]
    constructor
    · intro op
      obtain ⟨⟨⟩,v,find,run⟩ := (bind_ok_iff ..).mp op
      rw [checkRun] at run
      split at run
      · contradiction
      · next yes =>
        cases run
        exact ⟨t,rfl,out,find,yes⟩
    · rintro ⟨v,eq,_,find,yes⟩
      cases eq
      rw [bind find,checkRun,ite_eq_right yes]

end Program.CancelMovementPlan
