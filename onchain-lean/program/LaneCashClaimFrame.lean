import LaneCashClaimTerms

namespace Program.LaneCashClaimFrame
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open Governance (asBytes field)
open EventBuffer FundBuffer
open LaneEndEventWord (putWord putByte)
open LaneCashWire (Accounts)
open LaneCashPlan (Plan)
variable {s t u : SvmState} {ctx p r m b key prior rev : Ptr}
    {ma pos record : Raw} {xs ys : Bytes} {cap n : Nat} {a : Accounts} {plan : Plan}

open LaneCashClaimBody (rates values amounts)
open LaneCashWire (money market)
open LaneCashPlan (out)
open LaneCashEvents (revision first changed)
open LaneEndWire (set)
open LaneEndField (same len)
open Portfolio (Row valid due settled)
open WideDivide (pack)
open WideMemory (value)
variable {x : Row} {y : LaneCashMove.Funds} {ks : List Key} {pair : Option LaneCashPlan.AccountsPaid}

open LaneCashProvisional (Shape root slot ms ps)
open LaneCashPacked (Packed)
open CollectSequence (bind refused)
variable {seq : Ptr} {e : Governance.Env} {rows : List Raw} {req : LaneCashWire.Request}

open LaneCashClaimTerms (Terms)
open LaneCashClaim (Posted)

structure Inputs (s : SvmState) (ctx m p r rev : Ptr) (a : Accounts) (x : Row)
    (y : LaneCashMove.Funds) (pair : Option LaneCashPlan.AccountsPaid) (ks : List Key) : Prop where
  terms : Terms a (out a x y pair ks)
  ok : valid x
  posted : Posted (out a x y pair ks) rev
  packed : Packed s ctx x a
  room : 296 ≤ s.stackSp.toNat
  below : s.stackSp.toNat ≤ ctx.toNat
  before : ctx.toNat+472 ≤ p.toNat
  key : LaneCashEventKey.KeySource s ctx a.position.account.key
  margin : Source s m (root a (out a x y pair ks)).data
  position : Source s p (slot a (out a x y pair ks)).data
  record : BytesAt s r a.execution.data

variable (h : Inputs s ctx m p r rev a x y pair ks)
include h

theorem seqRead : (s.readU64 (r+108)).toNat = read a.execution.data 108 8 :=
  read64 h.record 108 (by rw [h.terms.shape.execution];decide)

theorem check :
    (rev != 0 || LaneCashChange.test s ctx p) = changed a (out a x y pair ks) :=
  LaneCashChange.checked
    (LaneCashChange.inputs h.ok h.position.image (ps h.terms.shape)
      (LaneCashProvisional.signed h.terms.shape _) h.packed.position rfl) h.posted

theorem emit (ok : revision a < 2^64) :
    ∃ t, LaneCashPool.claim ctx m p r rev s = .ok () t ∧
      GovernEmit.Emits s t (LaneCashEvents.claim a (out a x y pair ks)) ∧
      t.stackSp = s.stackSp-296 := by
  have fit := Nat.le_trans h.before (Nat.le_of_lt p.toNat_lt)
  have read := seqRead h
  have start : LaneCashClaimStart.Inputs s ctx m p a.position.account.key
      (root a (out a x y pair ks)) (slot a (out a x y pair ks)) :=
    ⟨h.room,h.key,h.margin,h.position,by rw [ms h.terms.shape];decide,ps h.terms.shape⟩
  have last := LaneCashPacked.inputs (y:=y) (pair:=pair) (ks:=ks) h.packed h.ok fit
    h.below h.position (ps h.terms.shape)
  obtain ⟨t,op,log,level⟩ := LaneCashClaim.run start last rfl
    ((LaneCashClaimTerms.room read).mpr ok) rev
  rw [LaneCashClaimTerms.payload h.terms read ok h.posted] at log
  exact ⟨t,op,log,level⟩

end Program.LaneCashClaimFrame
