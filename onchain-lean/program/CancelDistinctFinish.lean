import CancelDistinctDebit

namespace Program.CancelDistinctFinish
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open CancelAliasWindow (Window)
open CancelAliasMask (Original)
variable {s t u bank : SvmState} {ctx p len : Ptr}
variable {xs : List SerializedAccSpec} {m : Nat} {ip : Raw}
variable {r cell : Ptr} {k : Key}
open CancelIsolatedPath (prior)
variable {l : Ptr} {rec layout : Raw}
open CancelPriorStart (finish)
variable {j : Nat}
open CancelArrivalRoute (Record Live)
open CancelRenewVisits (mask)
open TickHandoff (outsidePage)
open CancelMovementMember (idleBytes)
variable {cap : Ptr} {b : TickPath.Site}

variable (win : Window bank s p xs len ctx m)
    (hi : ctx.toNat+424 ≤ 0x400000000)
    (sep : 0x400000000 ≤ r.toNat)
    (done : mask t ctx = true)
include win hi

theorem complete (same : ∀ j : Ptr, ctx.toNat ≤ j.toNat → j.toNat < ctx.toNat+40 → t.mem j = s.mem j)
    (yes : mask t ctx = true) : CancelIsolatedIndex.Original xs := by
  have size : (ctx+24).toNat = ctx.toNat+24 := u64_add_ofNat_toNat_noWrap (k:=24) (by omega)
  have used : (ctx+32).toNat = ctx.toNat+32 := u64_add_ofNat_toNat_noWrap (k:=32) (by omega)
  have first : t.readU64 (ctx+24) = s.readU64 (ctx+24) :=
    MemBytes.readU64_of_mem_eq (by omega) (fun j ge lt => same j (by omega) (by omega))
  have next : t.readU64 (ctx+32) = s.readU64 (ctx+32) :=
    MemBytes.readU64_of_mem_eq (by omega) (fun j ge lt => same j (by omega) (by omega))
  rw [mask,first,next,win.view.size] at yes
  exact CancelAliasMask.complete win.view.bank.wire win.view.many win.view.cap win.view.prior yes

include sep done

theorem idle (h : Record s ctx r rec) (no : s.readU8 (ctx+240) ≠ 1)
    (data : BytesAt s (ctx+240) (idleBytes ip)) (space : 112 ≤ s.stackSp.toNat)
    (ok : CancelArrival.finish ctx r l s = .ok () t) : CancelIsolatedIndex.Original xs := by
  have len : (idleBytes ip).length = 27 := by unfold idleBytes;split <;> rfl
  obtain ⟨u,op,saved⟩ := CancelArrivalStamp.idle h no data len space l
  rw [op] at ok
  cases ok
  have fit := h.data.fits
  rw [h.size] at fit
  have pos : (r+81).toNat = r.toNat+81 := u64_add_ofNat_toNat_noWrap (k:=81) (by omega)
  have lo := win.lo
  refine complete win hi ?_ done
  intro j ge lt
  exact saved.keep j (by omega) (by unfold inSpanNat;omega)

theorem live (h : Live s ctx r l cap rec b)
    (ok : CancelArrival.finish ctx r l s = .ok () t) : CancelIsolatedIndex.Original xs := by
  obtain ⟨d,receipt⟩ := CancelArrivalApply.receipt h ok
  have fit := h.record.data.fits
  rw [h.record.size] at fit
  have pos : (r+81).toNat = r.toNat+81 := u64_add_ofNat_toNat_noWrap (k:=81) (by omega)
  have start : (ctx+240).toNat = ctx.toNat+240 := u64_add_ofNat_toNat_noWrap (k:=240) (by omega)
  have gen : (ctx+240+19).toNat = (ctx+240).toNat+19 :=
    u64_add_ofNat_toNat_noWrap (k:=19) (by omega)
  have lay := TickCounter.layout h.cell.data h.cell.size h.cell.off
  have high := h.high
  have lo := win.lo
  refine complete win hi ?_ done
  intro j ge lt
  exact receipt.keep j (by omega) (outsidePage lay (by unfold inSpanNat;omega))
    (by unfold inSpanNat;omega) (by unfold inSpanNat;omega)

end Program.CancelDistinctFinish
