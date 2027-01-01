import LaneCashRows

namespace Program.LaneCashMapped
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open LaneCashPlan (AccountsPaid)
open CollectPoolLocator (Located Sized Data Layout)
open LaneCashWire (Accounts)
open Governance (Env)
open LaneCashRows (Binding update paidRows)
open LaneCashLocate (Services)
open CollectView (View)
open AccountView (dataPtr)
variable {s t u : SvmState} {ctx ip : Ptr} {pool : Raw} {n : Nat} {z : AccountsPaid} {D : Layout}
    {rows : List Raw} {used : List Key} {la pa seq : Ptr} {e : Env} {ac : Accounts} {lk pk : Key}
    {market : UInt32} {w : Raw}

/-- A 76-byte ledger can appear on either side of the settlement pool. -/
def Ledgers (D : Layout) :=
  ∀ k j, D.size k = 76 → 0 < D.size j → j ≠ k →
    (D.ptr j).toNat + D.size j ≤ (D.ptr k).toNat ∨ (D.ptr k).toNat+76 ≤ (D.ptr j).toNat

theorem full (separate : Ledgers D) (b : Binding D z)
    (data : Data D s rows) (sz : Sized D rows)
    (layout : LaneCashJournal.Layout ctx (D.ptr z.ledger.account.key) (D.ptr z.pool.account.key))
    (left : BytesAt s (D.ptr z.ledger.account.key) z.ledger.data)
    (right : BytesAt s (D.ptr z.pool.account.key) z.pool.data)
    (post : LaneCashPosted.Output s t (D.ptr z.ledger.account.key) (D.ptr z.pool.account.key)
      z.allocation) :
    Data D t (paidRows z rows) := by
  rw [LaneCashRows.mapped]
  intro r hr
  obtain ⟨w,mem,rfl⟩ := List.mem_map.mp hr
  unfold update
  split
  · exact LaneCashImage.shard post layout right b.shard
  next np =>
    split
    · exact LaneCashImage.ledger post layout left b.ledger
    next nl =>
      apply FundEvent.move (data w mem)
      intro j ge lt
      have size := sz w mem
      have pos : 0 < D.size w.account.key := by omega
      have apartL := separate _ _ b.sizeL pos nl
      have apartP := D.apart _ _ b.sizeP pos np
      exact post.keep j (by omega) (by omega) (by omega)

theorem size (sz : Sized D rows) (ok : LaneCashPlan.load e ac rows = some (z.ledger,z.pool))
    (keys : LaneCashKeys.Keys e ac lk pk market) : Binding D z := by
  obtain ⟨lenL,lenP,memL,memP⟩ := LaneCashPair.sizes ok keys
  exact ⟨lenL,lenP,(sz _ memL).trans lenL,(sz _ memP).trans lenP⟩

theorem cursorEq (v : View s ctx rows used) (effect : CollectView.Effect s t ctx n) :
    t.readU64 (ctx+152) = s.readU64 (ctx+152) := by
  have lo := v.lo
  have hi := v.hi
  have off : (ctx+152).toNat = ctx.toNat+152 := u64_add_ofNat_toNat_noWrap (k:=152) (by omega)
  exact MemBytes.readU64_of_mem_eq (by omega) (fun j _ _ => effect.keep j (by omega) (.inr (by omega)))

theorem written (h : Services s ctx (ip+53) rows used e ac lk pk market)
    (atPtr : Located D.ptr (s.readU64 (ctx+152)) rows) (sz : Sized D rows)
    (low : ctx.toNat+472 ≤ 0x400000000) (separate : Ledgers D)
    (ok : LaneCashPlan.load e ac rows = some (z.ledger,z.pool))
    (rc : LaneCashPay.Receipt s t ctx ip D rows used z seq) :
    Located D.ptr (s.readU64 (ctx+152)) (paidRows z rows) ∧
    Sized D (paidRows z rows) ∧ Data D t (paidRows z rows) := by
  obtain ⟨u,la,pa,load,addrL,addrP,post⟩ := rc.history
  have b := size (z:=z) sz ok h.keys
  have layout := LaneCashPair.layout h atPtr sz low ok load
  have before := CollectPoolLocator.original (d:=D) load.view.tab
    (by rw [cursorEq h.view load.effect];exact atPtr)
  have left : BytesAt u (dataPtr la) z.ledger.data := ⟨load.ledger.bytes.fits,load.ledger.bytes.data⟩
  have right : BytesAt u (dataPtr pa) z.pool.data := ⟨load.shard.bytes.fits,load.shard.bytes.data⟩
  rw [addrL,addrP] at layout post
  rw [addrL] at left
  rw [addrP] at right
  obtain ⟨located,sized⟩ := LaneCashRows.locations b atPtr sz
  exact ⟨located,sized,full separate b before sz layout left right post⟩

end Program.LaneCashMapped
