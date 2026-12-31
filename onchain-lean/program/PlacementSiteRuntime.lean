import PlacementSiteRecord

namespace Program.PlacementSiteRuntime
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open GovernInput
open PlacementBankTail (Tail rest)
open PlacementBankInput (rows slots)
open PlacementBankStep (Ready)
open AccountView (dataPtr)
open TickOldCell (saved)
open CollectTable (input)
open CollectView (View)
open CollectSequence (bind refused)
open Governance (field)
variable {s t u v w z : SvmState} {p len height ctx r a l acc : Ptr}
    {xs : List SerializedAccSpec} {keys : Nat → Key} {e : Governance.Env}
    {rec layout raw ip : Raw} {k : Key} {prior : List Key} {n : Nat}
    {loc : Venue.Tick.Location}

open PlacementPageSlot (Slot)
open TickPriorPage (loaded)
open TickInspect (signLot)

open PlacementMemberDecision (kind Valid Built)
open TickMemberRead (orders)
open TickMemberWeight (member)
open Venue.Release (leg)
open TickLocationImage (locationBytes)
open PlacementMemberSource (Source)

open PlacementSite (Data origin site shard Admitted)
open TickAddress (search buffer)
open TickPriorPage (matchesRecord)
open PlacementPageDecision (Eligible)
open TickBefore (indexed)

/-- Equality of the optional runtime answer including the returned bump.
An unsuccessful derivation is permitted. -/
def Service (t : SvmState) (ctx r : Ptr) (e : Governance.Env) (ip rec layout : Raw) :=
  let y := saved t ctx r
  PlacementFindResult.result (buffer y+88) (search y ctx r (ctx+240)) =
    e.derive (TickHeader.seeds layout (shard rec) (site ip layout))

theorem key (response : Service t ctx r e ip rec layout) :
    Address.result (search (saved t ctx r) ctx r (ctx+240)) (buffer (saved t ctx r)+88) =
      Venue.Tick.pageKey e layout (shard rec) (site ip layout) := by
  change _ = (e.derive (TickHeader.seeds layout (shard rec) (site ip layout))).map Prod.fst
  unfold Service at response
  dsimp only at response
  rw [← response]
  cases search (saved t ctx r) ctx r (ctx+240) with
  | err => rfl
  | ok c z =>
    by_cases yes : c = 0
    · subst c;rfl
    · simp only [Address.result,PlacementFindResult.result,beq_iff_eq,yes,ite_false];rfl

theorem bump (response : Service t ctx r e ip rec layout)
    (answer : Venue.Tick.pageKey e layout (shard rec) (site ip layout) = some k)
    (op : search (saved t ctx r) ctx r (ctx+240) = .ok 0 u) :
    e.derive (TickHeader.seeds layout (shard rec) (site ip layout)) =
      some (k,u.readU8 (buffer (saved t ctx r)+120)) := by
  have eq := (key response).trans answer
  rw [op] at eq
  have id : BankWire.identity (readPubkey u (buffer (saved t ctx r)+88)) = k :=
    Option.some.inj eq
  unfold Service at response
  dsimp only at response
  rw [← response,op]
  change some (_,u.readU8 (buffer (saved t ctx r)+88+32)) = _
  rw [id,UInt64.add_assoc]
  rfl

structure Bank (s w : SvmState) (p len : Ptr) (xs : List SerializedAccSpec)
    (ctx a r l : Ptr) (e : Governance.Env) (ip rec layout : Raw) (prior : List Key) : Prop where
  wire : BankObserved.Input s p xs len
  frame : ∃ n, Frame s w n
  room : 336 ≤ w.stackSp.toNat
  below : ctx.toNat+424 ≤ s.stackSp.toNat
  start : w.readU64 (ctx+152) = accPtr p xs 10
  view : View w ctx (rest s p xs) prior
  program : Address.Stored (input w) (w.readU64 ctx) e.runtime.clearing
  data : Data w ctx a r l ip rec layout

variable (bank : Bank s w p len xs ctx a r l e ip rec layout prior)
    (active : kind ip = 1) (good : Admitted ip rec layout)
    (built : Built w t ctx a l ip)
include bank active good built

theorem savedFrame :
    let y := saved t ctx r
    (∃ n, Frame s y n) ∧ y.readU64 (ctx+152) = accPtr p xs 10 ∧
    View y ctx (rest s p xs) prior ∧
    Address.Stored (input y) (y.readU64 ctx) e.runtime.clearing ∧
    BytesAt y r rec.data ∧ BytesAt y (ctx+240) (locationBytes (site ip layout)) ∧
    240 ≤ t.stackSp.toNat := by
  obtain ⟨fr,_,bytes,_⟩ := PlacementSite.live bank.data active good built
  have hi := bank.data.limit
  have gap := bank.below
  have lo := bank.view.lo
  have high := bank.data.high
  have sp := bank.room
  have lev := fr.level
  obtain ⟨out,old⟩ := BankReleaseLive.generation fr (by omega) r bytes
  have localFrame := PlacementMemberKeep.member out hi
  have keep := PlacementMemberKeep.below localFrame lo
  obtain ⟨n,base⟩ := bank.frame
  have first := base.level
  have last := localFrame.level
  have pos : (ctx+152).toNat = ctx.toNat+152 := u64_add_ofNat_toNat_noWrap (k:=152) (by omega)
  have prev : (saved t ctx r).readU64 (ctx+152) = w.readU64 (ctx+152) :=
    MemBytes.readU64_of_mem_eq (by omega) (fun j ge lt => localFrame.keep j (by omega) (.inl (by omega)))
  have pid : (saved t ctx r).readU64 ctx = w.readU64 ctx :=
    MemBytes.readU64_of_mem_eq (by omega) (fun j ge lt => localFrame.keep j (by omega) (.inl (by omega)))
  refine ⟨⟨n+96,by omega,fun j ge => (keep.keep j (by omega)).trans (base.keep j ge),
    keep.quiet.trans base.trace⟩,prev.trans bank.start,PlacementMemberKeep.view bank.view hi localFrame,
    ?_,FundEvent.move bank.data.record (fun j ge _ => keep.keep j (by omega)),old,by omega⟩
  rw [pid]
  exact CollectProgress.held (fun j ge => keep.keep j (by omega)) bank.program

end Program.PlacementSiteRuntime
