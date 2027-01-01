import CrossDeficitPublish
import CrossDeficitEligible

namespace Program.CrossDeficitClose
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open CashAccounts hiding Runtime
open Governance (field asBytes)
open AccountView (keyPtr dataPtr)
open StartRule (Runtime)
open OrderRule (Row)
open AdlPermitRule (pda linked current address)
open MarketReservesRule (typed)
open CrossDeficitRule
variable {rt : Runtime} {slot : UInt64} {b : Bundle} {ix : Bytes} {rest : List Row}
    {xs ys : List Item} {x : Item}

open CollectSequence (bind refused)
open CrossDeficitPlan (Track finish fits signal)
open CrossDeficitPublish (publish Published)
open CrossDeficitSteps (close)
open CrossDeficitCounters (room)
variable {s t u : SvmState} {ctx ma session prev n : Ptr} {a : Track}

def precheck (ctx n prev : Ptr) : SolanaM Unit := do
  SolanaM.require (n > prev) 6033
  Collect.finish ctx

def fit (session n : Ptr) : SolanaM Unit := do
  Owner.check (n <= 16 && 103+4*n <= (← AccountView.dataLen session))

theorem parts (ctx ma session prev : Ptr) :
    close ctx ma session prev = (do
      let n ← loadU64 ctx 144
      precheck ctx n prev
      publish ctx ma (dataPtr session)
      fit session n : SolanaM Unit) := by
  simp only [close,precheck,publish,CrossDeficitReport.issue,fit,GovernRole.assoc]

abbrev covered (b : Bundle) (rest : List Row) (xs : List Item) (a : Track) :=
  prior b < a.markets.length ∧ (rest.map (·.raw.account.key)).all (used xs).contains = true

structure Inputs (s : SvmState) (ctx ma session prev : Ptr) (b : Bundle) (rest : List Row)
    (xs : List Item) (a : Track) : Prop where
  size : (s.readU64 (ctx+24)).toNat = rest.length
  cap : rest.length ≤ 64
  tracked : CrossDeficitMask.tracked (s.readU64 (ctx+32)) rest (used xs)
  count : (s.readU64 (ctx+144)).toNat = a.markets.length
  prior : prev.toNat = CrossDeficitRule.prior b
  holds : a.markets.length ≤ 16
  data : (s.readU64 (session+ABI.accDataLenOffset)).toNat = b.s.raw.data.length
  low : ctx.toNat+256 ≤ session.toNat
  high : session.toNat+88 = (dataPtr session).toNat
  report : CrossDeficitPublish.Inputs s ctx ma (dataPtr session) b xs a

variable (h : Inputs s ctx ma session prev b rest xs a)
include h

theorem grow : precheck ctx (s.readU64 (ctx+144)) prev s = .ok () s ↔ covered b rest xs a := by
  have add : s.readU64 (ctx+144) > prev ↔ prior b < a.markets.length := by
    rw [gt_iff_lt,UInt64.lt_iff_toNat_lt,h.count,h.prior]
  rw [precheck,bind_ok_iff,OwnerContext.one]
  simp only [require_ok_iff,add,decide_eq_true_eq]
  have test := CrossDeficitMask.complete (t:=s) h.size h.cap h.tracked
  constructor
  · rintro ⟨_,⟨ok,rfl⟩,op⟩
    exact ⟨ok,(test.mp op).1⟩
  · rintro ⟨ok,seen⟩
    exact ⟨s,⟨ok,rfl⟩,test.mpr ⟨seen,rfl⟩⟩

theorem rejected (fail : ¬covered b rest xs a) :
    ∃ code, precheck ctx (s.readU64 (ctx+144)) prev s = .err code s := by
  have no := mt (grow h).mp fail
  rw [precheck,SolanaM.require] at no ⊢
  split
  · rename_i yes
    rw [ite_eq_left yes] at no
    change Collect.finish ctx s ≠ .ok () s at no
    change ∃ code, Collect.finish ctx s = .err code s
    have onlyFail (flag : Bool) (bad : SolanaM.require flag 6028 s ≠ .ok () s) :
        ∃ code, SolanaM.require flag 6028 s = .err code s := by
      cases flag
      · exact ⟨6028,rfl⟩
      · exact (bad rfl).elim
    rw [Collect.finish,bind (RouteRule.wordLoad ..),bind (RouteRule.wordLoad ..)] at no ⊢
    exact onlyFail _ no
  · exact ⟨6033,rfl⟩

theorem finishFit (out : Published s t ctx ma (dataPtr session) b xs a) :
    fit session (s.readU64 (ctx+144)) t =
      if fits b a then .ok () t else .err Err.invalidAccountData t := by
  have := h.low
  have := h.high
  have := h.report.top
  have := h.holds
  have pos : (session+ABI.accDataLenOffset).toNat = session.toNat+80 :=
    u64_add_ofNat_toNat_noWrap (k:=80) (by omega)
  have m : (ma+101).toNat = ma.toNat+101 :=
    u64_add_ofNat_toNat_noWrap (k:=101) (by have := h.report.apart;omega)
  have q : (dataPtr session+90).toNat = (dataPtr session).toNat+90 :=
    u64_add_ofNat_toNat_noWrap (k:=90) (by omega)
  have len : t.readU64 (session+ABI.accDataLenOffset) = s.readU64 (session+ABI.accDataLenOffset) :=
    MemBytes.readU64_of_mem_eq (by omega) (fun j ge lt =>
      out.keep j (by omega) (by have := h.report.apart;unfold inSpanNat;omega)
        (by unfold inSpanNat;omega))
  have guard : (s.readU64 (ctx+144) <= 16 &&
       103+4*s.readU64 (ctx+144) <= s.readU64 (session+ABI.accDataLenOffset)) = true ↔ fits b a := by
    rw [Bool.and_eq_true,decide_eq_true_eq,decide_eq_true_eq,UInt64.le_iff_toNat_le,
      UInt64.le_iff_toNat_le,UInt64.toNat_add,UInt64.toNat_mul,h.data,h.count,
      show (103:Ptr).toNat = 103 by rfl,show (4:Ptr).toNat = 4 by rfl,show (16:Ptr).toNat = 16 by rfl,
      Nat.mod_eq_of_lt (by omega : 4*a.markets.length < 2^64),Nat.mod_eq_of_lt (by omega),
      and_iff_right h.holds]
  simp only [fit,AccountView.dataLen,rawLoadU64,Bind.bind,SolanaM.bind,len,Owner.check,
    SolanaM.require,guard]
  split <;> rfl

end Program.CrossDeficitClose
