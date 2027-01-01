import LaneEndRebase

namespace Program.LaneEndAfterPay
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open LaneEndWire
variable {s t u : SvmState} {ma lane pos : Raw}

open AccountView (dataPtr keyPtr)
open LaneEndFrame LaneEndAdvance LaneEndTailKeys LaneEndFunding
open LaneEndCredit (Ledger limit pay)
open LaneEndCarryTail (base)
open LaneEndRule (State settle withdrawable)
variable {m b l p q r : Ptr} {budget row cash : Raw} {d : Loc} {x y : State}
    {v w : SvmState} {paid old : Ledger} {k : Bool} {value : Nat}
open LaneEndCarry (Terms amount result)
open LaneEndCounter (fits)
open LaneEndMoney (credit)
open LaneEndCarryTail (afterPayment)
variable {f prior n pid : Ptr}

def width (x : State) := if credit x.money = 0 then 1 else 3

def allows (x : State) := (∃ a, pay x.money.ledger (credit x.money) = some a) ∧
    (credit x.money = 0 ∨ x.money.root + credit x.money ≤ limit)

def pending (ma pos : Raw) (x : State) (k : Bool) :=
  if x.money.residualSeq+1 < 2^64 ∧ (credit x.money = 0 ∨ x.money.root + credit x.money ≤ limit) then
    match pay x.money.ledger (credit x.money) with
    | some a => [LaneEndEvents.residual ma pos x (result x k a)]
    | none => []
  else []

theorem needs (nz : x.money.fraction ≠ 0) (yes : settle x k = some y) :
    x.money.residualSeq+1 < 2^64 ∧ allows x := by
  obtain ⟨_,_,_,op,_⟩ := LaneEndRule.decision.mp yes
  obtain ⟨ready,a,op,_⟩ := LaneEndMoney.decision.mp op
  simp only [LaneEndMoney.ready,Bool.and_eq_true,Bool.or_eq_true,beq_iff_eq,
    decide_eq_true_eq] at ready
  exact ⟨(ready.1.resolve_left nz).2,⟨a,op⟩,by omega⟩

def Denied (s : SvmState) (op : SolanaM Unit) (logs : List Bytes) :=
  ∃ c t, op s = .err c t ∧ traceOf t = traceOf (OwnerTriple.logged s logs) ∧
    OwnerReceipt.visible s (.err c t) = s

theorem silent {op : SolanaM Unit} {code : Ptr}
    (err : op s = .err code t) (trace : traceOf t = traceOf s) :
    Denied s op [] := by
  refine ⟨code,t,err,trace.trans ?_,rfl⟩
  simp [OwnerTriple.logged]

structure Prepared (s : SvmState) (b m l p r : Ptr) (d : Loc) (budget ma lane pos row : Raw)
    (old paid : Ledger) : Prop where
  keys : Setup s b m l p d ma lane pos
  start : Input s b d budget (credited ma (base budget ma lane pos row old).money) lane pos
  extra : At s r 100 row
  apart : d.p.toNat+157 ≤ r.toNat
  ms : ma.data.length = 1698
  space : 680 < s.stackSp.toNat
  paidOk : pay old (credit (base budget ma lane pos row old).money) = some paid
  cap : credit (base budget ma lane pos row old).money = 0 ∨
    read ma.data 83 8 + credit (base budget ma lane pos row old).money ≤ limit

variable (h : Prepared s b m l p r d budget ma lane pos row old paid)
    (terms : Terms row (base budget ma lane pos row old) f prior)
    (live : byte pos 44 = 0)
include h terms

theorem funded (seq : fits row 92) :
    Funded ma pos (base budget ma lane pos row old).money paid :=
  ⟨h.ms,h.start.position.size,rfl,rfl,.inr ⟨terms.valid,seq⟩,h.paidOk,h.cap⟩

theorem early (bad : ¬(fits row 92 ∧ n.toNat = width (base budget ma lane pos row old))) (k : Bool) :
    Denied s (afterPayment b m l p r f prior n k) [] := by
  have ready := LaneEndCarryBridge.carryInput h.keys h.apart h.start h.ms h.extra
  obtain ⟨c,t,err,_,quiet,_⟩ := LaneEndCarryLog.refused (n:=n) ready terms
    (fun a => bad ⟨a.1,(LaneEndCarry.length terms _).mp a.2⟩)
  exact silent (LaneEndCounter.fail err _) quiet

include live
theorem done (len : n.toNat = width (base budget ma lane pos row old))
    (yes : settle (base budget ma lane pos row old) k = some y) :
    ∃ t, afterPayment b m l p r f prior n k s = .ok () t ∧
      LaneEndCarryTail.Output s t b r d budget ma lane pos row (base budget ma lane pos row old) y :=
  LaneEndCarryTail.accepted h.keys h.start h.extra h.apart h.space live terms
    (funded h terms (needs terms.nonzero yes).1) len yes

theorem denied (eligible : withdrawable (base budget ma lane pos row old) k = true)
    (len : n.toNat = width (base budget ma lane pos row old))
    (no : settle (base budget ma lane pos row old) k = none) :
    Denied s (afterPayment b m l p r f prior n k)
      (pending ma pos (base budget ma lane pos row old) k) := by
  by_cases seq : fits row 92
  · obtain ⟨c,t,err,_,tr,back⟩ := LaneEndCarryTail.refusal h.keys h.start h.extra h.apart h.space
      live terms (funded h terms seq) len eligible no
    have perm : allows (base budget ma lane pos row old) := ⟨⟨paid,h.paidOk⟩,h.cap⟩
    have ok : (base budget ma lane pos row old).money.residualSeq+1 < 2^64 := seq
    have eq : pay (base budget ma lane pos row old).money.ledger
        (credit (base budget ma lane pos row old).money) = some paid := h.paidOk
    rw [pending,ite_eq_left (And.intro ok perm.2),eq]
    exact ⟨c,t,err,tr,back⟩
  · have bad : ¬ (base budget ma lane pos row old).money.residualSeq+1 < 2^64 := seq
    rw [pending,ite_eq_right (mt And.left bad)]
    exact early h terms (fun ok => seq ok.1) k

end Program.LaneEndAfterPay
