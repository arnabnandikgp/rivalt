import LaneCashScratch
import BankReleaseImages

namespace Program.LaneCashMarked
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open LaneCashWire (Accounts)
open LaneCashPrior (origin)
open Governance (Env)
open LaneCashPriorImage (loc)
open TickOldCell (saved)
open LaneCashIndex (Indexed)
open LaneCashPageTrace (Range)
open CollectTable (input)
open LaneCashOldPage (Selected)
open AccountView (dataPtr)
open BankReleaseMark (Mark)
variable {s t u : SvmState} {ctx ip r layout acc p m : Ptr} {a : Accounts} {rows : List Raw}
    {e : Env} {raw : Raw} {k : Key} {x : Venue.Tick.Member} {l : Venue.Tick.Location}

def marked (u : SvmState) (ctx acc : Ptr) := u.writeU64 (ctx+416) (dataPtr acc)

theorem before (idx : Indexed s t ctx ip r layout a) :
    Mark t (ctx+240) (loc a) (origin a) := by
  obtain ⟨limits,whole⟩ := LaneCashOldPage.bounds idx
  exact ⟨idx.bytes,idx.fields,by rw [idx.image.1,whole],limits⟩

theorem after (idx : Indexed s t ctx ip r layout a)
    (h : Selected t u ctx r a e rows k raw acc) (hi : ctx.toNat+432 ≤ 0x400000000) :
    Mark (marked u ctx acc) (ctx+240) (loc a) (origin a) := by
  have level := idx.frame.level
  have low := idx.source.below
  have pos : (ctx+240).toNat = ctx.toNat+240 := u64_add_ofNat_toNat_noWrap (k:=240) (by omega)
  have dst : (ctx+416).toNat = ctx.toNat+416 := u64_add_ofNat_toNat_noWrap (k:=416) (by omega)
  have im := BankReleaseImages.savedMark (before idx) hi r
  have lo : (saved t ctx r).stackSp.toNat ≤ ctx.toNat := by change t.stackSp.toNat ≤ _;omega
  exact BankReleaseMark.afterLookup im h.effect lo (by omega) (by omega) (by omega) _

theorem tag (image : Mark t m l x) : t.readU8 m = 1 := by
  have h := image.data.data 0 (by rw [TickLocationImage.length];decide)
  rw [show UInt64.ofNat 0 = 0 by rfl,UInt64.add_zero] at h
  exact h

theorem transfer (im : GovernInput.Image (input u) acc raw)
    (hi : p.toNat+8 ≤ 0x400000000) (q : Ptr) :
    GovernInput.Image (input (u.writeU64 p q)) acc raw := by
  apply CollectTable.moved _ im
  intro j above
  change 0x400000000 ≤ j.toNat at above
  exact MemBytes.writeU64_mem_outside _ _ _ _ (by omega) (by omega)

theorem window (h : Selected t u ctx r a e rows k raw acc)
    (lo : t.stackSp.toNat ≤ ctx.toNat) (hi : ctx.toNat+432 ≤ 0x400000000)
    (bound : Range (saved t ctx r) rows k) :
    17179869184 ≤ (dataPtr acc).toNat ∧ (dataPtr acc).toNat+4393 < 2^64 := by
  have stable := h.effect.above lo (by omega)
  have im := CollectTable.moved (t:=saved t ctx r) (fun j high => (stable j high).symm) h.image
  have cap := bound raw h.lookup acc im
  have shift : (dataPtr acc).toNat = acc.toNat+88 := u64_add_ofNat_toNat_noWrap (k:=88) (by omega)
  exact ⟨im.above,by omega⟩

theorem body (idx : Indexed s t ctx ip r layout a)
    (h : Selected t u ctx r a e rows k raw acc) (hi : ctx.toNat+432 ≤ 0x400000000)
    (space : 240 ≤ u.stackSp.toNat) :
    TickBody.Input (marked u ctx acc) (dataPtr acc) (ctx+240) (loc a).offset raw (origin a) := by
  have dst : (ctx+416).toNat = ctx.toNat+416 := u64_add_ofNat_toNat_noWrap (k:=416) (by omega)
  have pos : (ctx+240).toNat = ctx.toNat+240 := u64_add_ofNat_toNat_noWrap (k:=240) (by omega)
  have lo := h.table.lo
  have above : 0x400000000 ≤ (dataPtr acc).toNat := h.image.above
  have image : GovernInput.Image (input (marked u ctx acc)) acc raw :=
    transfer (p:=ctx+416) h.image (by omega) _
  have data := (CollectTable.image image (show u.stackSp.toNat ≤ 0x400000000 by omega)).bytes
  exact BankReleaseMark.real (after idx h hi) data h.length (Nat.le_trans (by decide) space)
    (show u.stackSp.toNat ≤ (ctx+240).toNat by omega) (by omega) (Venue.Tick.splitTick ..).1

end Program.LaneCashMarked
