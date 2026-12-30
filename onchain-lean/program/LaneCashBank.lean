import LaneCashMapped

namespace Program.LaneCashBank
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open LaneCashPlan (AccountsPaid out journal witnesses)
open CollectPoolLocator (Located Sized Data Layout)
open LaneCashWire (Accounts)
open Governance (Env)
open LaneCashLocate (Services)
open CollectView (View)
open LaneCashMapped (Ledgers)
open LaneCashClaim (Posted)
open Portfolio (Row)
open CollectMask (Tracked)
variable {s t u : SvmState} {l ctx ip : Ptr} {z : AccountsPaid} {D : Layout} {rows : List Raw}
    {used : List Key} {la pa seq : Ptr} {e : Env} {ac : Accounts} {lk pk : Key} {market : UInt32}
    {x : Portfolio.Row} {y : LaneCashMove.Funds} {w : Raw} {m b : Ptr} {plan : LaneCashPlan.Plan}
    {older : List Key}

def spent (plan : LaneCashPlan.Plan) : Nat := if plan.paid.isSome then 200 else 0

def outside (D : Layout) (plan : LaneCashPlan.Plan) (j : Ptr) :=
  match plan.paid with
  | none => True
  | some z =>
    let lp := D.ptr z.ledger.account.key
    let pp := D.ptr z.pool.account.key
    (j.toNat < lp.toNat+44 ∨ lp.toNat+52 ≤ j.toNat) ∧
    (j.toNat < lp.toNat+60 ∨ lp.toNat+76 ≤ j.toNat) ∧
    (j.toNat < pp.toNat+48 ∨ pp.toNat+88 ≤ j.toNat)

structure Bank (D : Layout) (s : SvmState) (ctx : Ptr) (rows : List Raw) (used : List Key) : Prop where
  view : View s ctx rows used
  atPtr : Located D.ptr (s.readU64 (ctx+152)) rows
  sz : Sized D rows
  apart : Ledgers D
  low : ctx.toNat+472 ≤ 0x400000000

structure Result (D : Layout) (s t : SvmState) (ctx : Ptr) (rows : List Raw)
    (plan : LaneCashPlan.Plan) (older : List Key) (seq : Ptr) : Prop where
  posted : Posted plan seq
  data : Data D t (journal plan rows)
  located : Located D.ptr (s.readU64 (ctx+152)) (journal plan rows)
  sizes : Sized D (journal plan rows)
  depth : t.stackSp.toNat + spent plan = s.stackSp.toNat
  mask : Tracked (t.readU64 (ctx+32)) rows (witnesses plan ++ older)
  known : ∀ k ∈ witnesses plan ++ older, ∃ w ∈ rows, w.account.key = k
  keep : ∀ j : Ptr, s.stackSp.toNat ≤ j.toNat →
    (j.toNat < ctx.toNat+32 ∨ ctx.toNat+40 ≤ j.toNat) →
    outside D plan j → t.mem j = s.mem j
  below : ∀ j : Ptr, s.stackSp.toNat ≤ j.toNat → j.toNat < D.base →
    (j.toNat < ctx.toNat+32 ∨ ctx.toNat+40 ≤ j.toNat) → t.mem j = s.mem j
  quiet : traceOf t = traceOf s

theorem idle (bank : Bank D s ctx rows (used ++ older)) (ac : Accounts) (x : Row) (y : LaneCashMove.Funds) :
    Result D s s ctx rows (out ac x y none used) older 0 :=
  ⟨rfl,CollectPoolLocator.original bank.view.tab bank.atPtr,bank.atPtr,bank.sz,rfl,bank.view.tracked,
    bank.view.known,fun _ _ _ _ => rfl,fun _ _ _ _ => rfl,rfl⟩

theorem paid (bank : Bank D s ctx rows (used ++ older)) (svc : Services s ctx (ip+53) rows (used ++ older) e ac lk pk market)
    (ok : LaneCashPlan.load e ac rows = some (z.ledger,z.pool))
    (rc : LaneCashPay.Receipt s t ctx ip D rows (used ++ older) z seq) (x : Row) (y : LaneCashMove.Funds) :
    Result D s t ctx rows (out ac x y (some z) used) older seq := by
  obtain ⟨loc,sz,im⟩ := LaneCashMapped.written svc bank.atPtr bank.sz bank.low bank.apart ok rc
  obtain ⟨u,la,pa,found,addrL,addrP,post⟩ := rc.history
  have b := LaneCashMapped.size (z:=z) bank.sz ok svc.keys
  have left := D.low _ (by rw [b.sizeL];decide : 0 < D.size z.ledger.account.key)
  have right := D.low _ (by rw [b.sizeP];decide : 0 < D.size z.pool.account.key)
  have lo := bank.view.lo
  have upper : ctx.toNat+472 ≤ (D.ptr z.ledger.account.key).toNat ∧
      ctx.toNat+472 ≤ (D.ptr z.pool.account.key).toNat := by
    have l := LaneCashPair.layout svc bank.atPtr bank.sz bank.low ok found
    rw [addrL,addrP] at l
    exact ⟨l.ledger,l.shard⟩
  rw [addrL,addrP] at post
  have m : t.readU64 (ctx+32) = u.readU64 (ctx+32) := by
    have := bank.low
    have off : (ctx+32).toNat = ctx.toNat+32 := u64_add_ofNat_toNat_noWrap (k:=32) (by omega)
    exact MemBytes.readU64_of_mem_eq (by omega) (fun j _ _ =>
      post.keep j (by omega) (by omega) (by omega))
  have nz : seq ≠ 0 := by
    intro eq
    have pos := rc.positive
    rw [eq,UInt64.toNat_zero] at pos
    omega
  refine ⟨show seq ≠ 0 ∧ seq.toNat = z.allocation.sequence from ⟨nz,rc.revision⟩,im,loc,sz,
    by rw [post.level];exact found.effect.level,by rw [m];exact found.view.tracked,
    found.view.known,?_,?_,post.quiet.trans found.effect.trace⟩
  · intro j ge skip keep
    exact (post.keep j keep.1 keep.2.1 keep.2.2).trans (found.effect.keep j ge skip)
  · intro j ge lt skip
    exact (post.keep j (by omega) (by omega) (by omega)).trans (found.effect.keep j ge skip)

end Program.LaneCashBank
