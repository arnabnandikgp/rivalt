import LaneCashCopy
import LaneCash

namespace Program.LaneCashDebit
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

open OwnerDual (Both start leftStep rightStep)

def debit (ctx m p cash free : Ptr) : SolanaM Unit := do
  storeU64 m 83 free
  storeU64 p 45 cash
  storeU64 p 149 (← loadU64 ctx 464)

def pay (ctx m p r : Ptr) : SolanaM Unit := do
  let rev ← LaneCashPool.post ctx p
  LaneCashCopy.finish ctx m p r rev

theorem branch (c : Prop) [Decidable c] (x y : SolanaM Unit) (k : Unit → SolanaM Unit) :
    ((if c then x else y) >>= k) = (if c then x >>= k else y >>= k) := by
  split <;> rfl

theorem parts (ctx m p l b r n : Ptr) :
    LaneCash.withdraw ctx m p l b r n = (do
      let result ← LaneCashFree.check ctx m p l b n
      debit ctx m p result.1 result.2
      pay ctx m p r : SolanaM Unit) := by
  simp only [LaneCash.withdraw,LaneCashFree.check,debit,pay,LaneCashCopy.finish,
    LaneCashNotify.notify,branch,GovernRole.assoc,CreateInvoke.pureBind]

structure Input (s : SvmState) (ctx m p : Ptr) (a : Accounts) : Prop where
  shape : Shape a
  margin : BytesAt s m a.margin.data
  position : BytesAt s p a.position.data
  sep : m.toNat+1698 ≤ p.toNat
  lower : ctx.toNat+472 ≤ m.toNat

structure Effect (s t : SvmState) (m p : Ptr) (a : Accounts) (plan : Plan) : Prop where
  accounts : Both s t m p (root a plan).data (slot a plan).data
  level : t.stackSp = s.stackSp

theorem run (h : Input s ctx m p a) (terms : LaneCashClaimTerms.Terms a plan)
    (frac : (s.readU64 (ctx+464)).toNat = plan.after.fraction) :
    ∃ t, debit ctx m p (UInt64.ofNat plan.after.cash) (UInt64.ofNat plan.after.free) s =
      .ok () t ∧ Effect s t m p a plan := by
  have lenM := h.shape.margin
  have lenP := h.shape.position
  have low := h.lower
  have bound := m.toNat_lt
  have gap := h.sep
  have off : (ctx+464).toNat = ctx.toNat+464 := u64_add_ofNat_toNat_noWrap (k:=464) (by omega)
  let free := UInt64.ofNat plan.after.free
  let cash := UInt64.ofNat plan.after.cash
  let u := (s.writeU64 (m+83) free).writeU64 (p+45) cash
  have pre := start h.margin h.position (by omega)
  have first := leftStep pre (StoreImage.word h.margin 83 free (by omega)) (length64 _ _ _ (by omega))
  have second := rightStep first (StoreImage.word first.right 45 cash (by omega)) (length64 _ _ _ (by omega))
  have read : u.readU64 (ctx+464) = s.readU64 (ctx+464) := by
    apply MemBytes.readU64_of_mem_eq (by omega)
    intro j l hi
    exact second.frame j (by unfold inSpanNat;omega) (by unfold inSpanNat;omega)
  have room : 149+8 ≤ (write64 a.position.data 45 cash).length := by
    rw [length64 _ _ _ (by omega)];omega
  have last := rightStep second (StoreImage.word second.right 149 (u.readU64 (ctx+464)) room)
    (length64 _ _ _ room)
  have c : cash.toNat = plan.after.cash := Nat.mod_eq_of_lt terms.cash
  have f : free.toNat = plan.after.free := Nat.mod_eq_of_lt terms.free
  refine ⟨u.writeU64 (p+149) (u.readU64 (ctx+464)),rfl,?_,rfl⟩
  have eq := (congrArg UInt64.toNat read).trans frac
  rw [write64,write64,write64,eq,c,f] at last
  exact last

end Program.LaneCashDebit
