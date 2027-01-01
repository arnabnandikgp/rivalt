import PlacementPostingDecision
import LaneCashMarked

namespace Program.PlacementDepartureMark
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open GovernInput
open PlacementBankTail (Tail rest)
open PlacementBankInput (rows slots)
open PlacementBankStep (Ready)
open AccountView (dataPtr)
open CollectTable (input)
open CollectView (View)
open CollectSequence (bind refused)
open BankReleaseMark (Mark)
open PlacementMemberDecision (kind Built)
open PlacementSite (Data origin site Admitted)
open PlacementSiteRuntime (Bank)
open TickPriorPage (loaded)
open TickOldCell (saved)
open Venue.Release (leg)
variable {s t u v w z : SvmState} {p len ctx r a l acc : Ptr}
    {xs : List SerializedAccSpec} {keys : Nat → Key} {e : Governance.Env}
    {rec layout raw ip : Raw} {k : Key} {prior : List Key} {n : Nat}
    {loc : Venue.Tick.Location} {x : Venue.Tick.Member}

theorem builtMark (d : Data s ctx a r l ip rec layout) (active : kind ip = 1)
    (good : Admitted ip rec layout) (built : Built s t ctx a l ip) :
    Mark t (ctx+240) (site ip layout) (origin ip) := by
  obtain ⟨off,nz⟩ := (TickMemberTag.indexed ..).mp active
  obtain ⟨small,qty⟩ := LaneCashFields.priorBound d.src.valid
  obtain ⟨limits,whole⟩ := BankReleaseMark.limits good.1.2.1 small nz qty
  have sz := d.src.size
  have cash : s.readU64 (a+45) = word ip 45 := OwnerRead.wordAt d.src.data 45 (by omega)
  have fraction : s.readU64 (a+149) = word ip 149 := OwnerRead.wordAt d.src.data 149 (by omega)
  have data := (PlacementSite.live d active good built).2.2.1
  obtain ⟨header,fields⟩ := built
  simp only [off,Bool.false_eq_true,ite_false,ite_eq_right nz,cash,fraction] at fields
  exact ⟨data,
    fields.2.1,by rw [header,cash];exact whole,limits⟩

theorem loadedMark {extra : List Raw} (pre : View s ctx extra prior)
    (hi : ctx.toNat+424 ≤ 0x400000000) (room : 240 ≤ s.stackSp.toNat)
    (old : Mark s (ctx+240) loc x) (op : loaded ctx r (ctx+240) s = .ok () t) :
    Mark t (ctx+240) loc x ∧ t.readU64 (ctx+240+19) = s.readU64 (r+100) := by
  obtain ⟨a,v,c,w,lookup,cell,_,_,rfl⟩ := (TickPriorPage.cell ..).mp op
  have initial := PlacementMemberKeep.view pre hi (PlacementMemberKeep.save s ctx r hi)
  obtain ⟨_,_,page⟩ := PlacementTickPage.page initial (by change 128 ≤ s.stackSp.toNat;omega) lookup
  obtain ⟨_,_,_,_,fr,_⟩ := PlacementTickCell.selected page room cell
  have low := pre.lo
  have lev : v.stackSp.toNat+128 = s.stackSp.toNat := page.effect.level
  have pos : (ctx+240).toNat = ctx.toNat+240 := u64_add_ofNat_toNat_noWrap (k:=240) (by omega)
  have gen : (ctx+240+19).toNat = (ctx+240).toNat+19 := u64_add_ofNat_toNat_noWrap (k:=19) (by omega)
  have dst : (ctx+416).toNat = ctx.toNat+416 := u64_add_ofNat_toNat_noWrap (k:=416) (by omega)
  refine ⟨BankReleaseMark.copy old (by omega) ?_,(PlacementTickVisit.words pre hi page fr).2.2⟩
  intro j ge lt away
  have kept := page.effect.keep j (by change s.stackSp.toNat ≤ _;omega) (.inr (by omega))
  exact (MemBytes.writeU64_mem_outside _ _ _ _ (by omega) (by omega)).trans
    ((fr.keep j (by omega)).trans (kept.trans
      (MemBytes.writeU64_mem_outside _ _ _ _ (by omega) (by omega))))

end Program.PlacementDepartureMark
