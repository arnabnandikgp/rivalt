import PlacementDepartureMark

namespace Program.PlacementDepartureStamp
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

open PlacementDepartureMark (builtMark loadedMark)

/-- The member used for removal is the one computed before reserving
margin. Its generation comes from the matched execution record. -/
structure Stamp (s : SvmState) (ctx : Ptr) (ip rec layout : Raw) : Prop where
  kindAt : s.readU8 (ctx+240) = kind ip
  live : kind ip = 1 → Mark s (ctx+240) (site ip layout) (origin ip) ∧
    (s.readU64 (ctx+240+19)).toNat = Wire.read rec.data 100 8

theorem prepared (bank : Bank s w p len xs ctx a r l e ip rec layout prior)
    (op : Tick.before ctx r a l w = .ok () v) : Stamp v ctx ip rec layout := by
  have hi := bank.data.limit
  have high := bank.data.high
  have endAt : r.toNat+124 ≤ 2^64 := by
    have cap := bank.data.record.fits
    rw [bank.data.recSize] at cap
    exact cap
  obtain ⟨valid,t,_,built,step⟩ :=
    (PlacementMemberDecision.decision bank.data.src (by omega) endAt).mp op
  by_cases active : kind ip = 1
  · rw [ite_eq_left active] at step
    have good := (PlacementSite.terms bank.data).mp valid
    have load := ((PlacementSiteRecord.indexedCase bank.data active good built).mp step).2
    have f := PlacementBefore.frame built hi
    have initial := PlacementMemberKeep.view bank.view hi f
    have level := f.level
    rw [PlacementBefore.cost,ite_eq_left active] at level
    have room := bank.room
    obtain ⟨mark,gen⟩ :=
      loadedMark initial hi (by omega) (builtMark bank.data active good built) load
    exact ⟨(LaneCashMarked.tag mark).trans active.symm,fun _ =>
      ⟨mark,by rw [gen];exact (PlacementSiteRecord.record bank.data active good built).2⟩⟩
  · rw [ite_eq_right active] at step
    cases step
    exact ⟨(TickMemberTag.classification built).1,fun h => (active h).elim⟩

theorem move (old : Stamp s ctx ip rec layout) (hi : ctx.toNat+424 ≤ 0x400000000)
    (keep : ∀ j : Ptr, ctx.toNat+240 ≤ j.toNat → j.toNat < ctx.toNat+323 → t.mem j = s.mem j) :
    Stamp t ctx ip rec layout := by
  have pos : (ctx+240).toNat = ctx.toNat+240 := u64_add_ofNat_toNat_noWrap (k:=240) (by omega)
  have gen : (ctx+240+19).toNat = (ctx+240).toNat+19 := u64_add_ofNat_toNat_noWrap (k:=19) (by omega)
  refine ⟨Eq.trans (keep _ (by omega) (by omega)) old.kindAt,?_⟩
  intro active
  obtain ⟨mark,stamp⟩ := old.live active
  have same : t.readU64 (ctx+240+19) = s.readU64 (ctx+240+19) :=
    MemBytes.readU64_of_mem_eq (by omega) (fun j lo lt => keep j (by omega) (by omega))
  exact ⟨BankReleaseMark.copy mark (by omega) (fun j lo lt _ => keep j (by omega) (by omega)),
    by rw [same,stamp]⟩

end Program.PlacementDepartureStamp
