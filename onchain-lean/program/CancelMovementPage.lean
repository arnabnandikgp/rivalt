import CancelMovementResult

namespace Program.CancelMovementPage
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open PlacementMemberDecision (kind Built)
open PlacementMemberSource (Source)
open TickMemberRead (orders)
open Venue.Release (leg)
open PlacementSite (Data origin site shard)
open BankReleaseMark (Mark)
open CollectSequence (bind refused)
variable {s t u v : SvmState} {ctx a l r held dest : Ptr} {ip rec layout : Raw}
open CancelMovementSlot (count changed preserved)
open CancelMovement (prepare plan select check)
open CancelMovementBranch (target)
open PlacementMemberWidth (Eligible)
open TickMemberImage (Image)
open TickMemberTag (tag)
open CancelMovementMember (Prepared admitted idleBytes)
open PlacementBefore (cost)
open PlacementMemberKeep (Local)
open CollectView (View)
variable {extra : List Raw} {prior : List Key}
open CancelMovementPlan (lookup capacity)
open PlacementTickWindow (Below)
variable {k : Key} {raw : Raw}
open CancelMovementVisit (Arrival Outcome pageFrame depth)
open CancelMovementResult (Input Valid)
open TickAddress (search buffer)
open CollectTable (input)
open Governance (field)
variable {e : Governance.Env}

/-- The service contract includes a possibly absent derivation and its
bump. The address bound applies just to the selected full-size page. -/
def Service (v : SvmState) (ctx r : Ptr) (e : Governance.Env) (ip rec layout : Raw) :=
  PlacementFindResult.result (buffer v+88) (search v ctx r (ctx+240)) =
    e.derive (TickHeader.seeds layout (shard rec) (site ip layout))

def Window (v : SvmState) (ctx : Ptr) (extra : List Raw) :=
  ∀ (row : Raw) acc, row.data.length = 4393 → TickVisit.Selected v ctx extra row acc →
    GovernInput.Image (input v) acc row → acc.toNat+4481 < 2^64

structure Runtime (t : SvmState) (ctx r a l : Ptr) (e : Governance.Env)
    (ip rec layout : Raw) (extra : List Raw) : Prop where
  program : Address.Stored (input t) (t.readU64 ctx) e.runtime.clearing
  record : BytesAt t r rec.data
  high : 0x400000000 ≤ r.toNat
  size : rec.data.length = 124
  market : field rec 75 4 = field layout 42 4
  service : ∀ v, prepare ctx a l t = .ok () v →
    Service v ctx r e ip rec layout ∧ Window v ctx extra

def Accepts (e : Governance.Env) (ip rec layout : Raw) (extra : List Raw) :=
  ∃ k raw, Venue.Tick.pageKey e layout (shard rec) (site ip layout) = some k ∧
    RiskWire.lookup extra k = some raw ∧ TickHeader.accepts e raw layout (shard rec) (site ip layout)

theorem key (svc : Service v ctx r e ip rec layout) :
    Address.result (search v ctx r (ctx+240)) (buffer v+88) =
      Venue.Tick.pageKey e layout (shard rec) (site ip layout) := by
  change _ = (e.derive (TickHeader.seeds layout (shard rec) (site ip layout))).map Prod.fst
  rw [← svc]
  cases search v ctx r (ctx+240) with
  | err => rfl
  | ok code z =>
    by_cases yes : code = 0
    · subst code;rfl
    · simp only [Address.result,PlacementFindResult.result,beq_iff_eq,yes,ite_false];rfl

theorem bump (svc : Service v ctx r e ip rec layout)
    (answer : Venue.Tick.pageKey e layout (shard rec) (site ip layout) = some k)
    (op : search v ctx r (ctx+240) = .ok 0 u) :
    e.derive (TickHeader.seeds layout (shard rec) (site ip layout)) =
      some (k,u.readU8 (buffer v+120)) := by
  have eq := (key svc).trans answer
  rw [op] at eq
  have id : BankWire.identity (readPubkey u (buffer v+88)) = k := Option.some.inj eq
  rw [← svc,op]
  change some (_,u.readU8 (buffer v+88+32)) = _
  rw [id,UInt64.add_assoc]
  rfl

structure Ready (v : SvmState) (ctx r : Ptr) (e : Governance.Env) (ip rec layout : Raw)
    (extra : List Raw) (prior : List Key) : Prop where
  view : View v ctx extra prior
  room : 128 ≤ v.stackSp.toNat
  service : Service v ctx r e ip rec layout
  window : Window v ctx extra
  visit : ∀ k, Venue.Tick.pageKey e layout (shard rec) (site ip layout) = some k →
    TickVisit.Inputs v ctx r (ctx+240) e rec layout (site ip layout) extra prior k

theorem ready (h : Input s t ctx r a l ip layout held extra prior)
    (rt : Runtime t ctx r a l e ip rec layout extra) (live : target ip = 1)
    (op : prepare ctx a l t = .ok () v) : Ready v ctx r e ip rec layout extra prior := by
  have src := CancelMovementSlot.source h.source h.change
  have out := CancelMovementMember.prepared src h.scale op
  obtain ⟨_,_,eq,same⟩ := CancelMovementBranch.mapping h.source.data h.source.size h.change
  have active := eq.trans live
  obtain ⟨valid,mark⟩ := out.live active
  rw [site,same] at valid mark
  have hi := h.hi
  have lo := h.view.lo
  have high := rt.high
  have level := h.room
  have pos : (ctx+240).toNat = ctx.toNat+240 := u64_add_ofNat_toNat_noWrap (k:=240) (by omega)
  have f := PlacementBefore.frame out.built hi
  have stack := f.level
  rw [cost,ite_eq_left active] at stack
  have pid : v.readU64 ctx = t.readU64 ctx :=
    MemBytes.readU64_of_mem_eq (by omega) (fun j ge lt => f.keep j (by omega) (.inl (by omega)))
  have stable := PlacementMemberKeep.below f lo
  obtain ⟨svc,window⟩ := rt.service v op
  have view := PlacementMemberKeep.view h.view hi f
  refine ⟨view,by omega,svc,window,?_⟩
  intro k answer
  refine ⟨view,by omega,?_,FundEvent.move rt.record (fun j ge _ => stable.keep j (by omega)),
    high,rt.size,rt.market,mark.data,by omega,valid,(key svc).trans answer,
    fun _ call => bump svc answer call⟩
  rw [pid]
  exact CollectProgress.held (fun j ge => stable.keep j (by omega)) rt.program

theorem selected (h : Ready v ctx r e ip rec layout extra prior)
    (op : Tick.page ctx r (ctx+240) v = .ok dest u) :
    ∃ k raw acc, Venue.Tick.pageKey e layout (shard rec) (site ip layout) = some k ∧
      RiskWire.lookup extra k = some raw ∧ TickHeader.accepts e raw layout (shard rec) (site ip layout) ∧
      TickVisit.Selected v ctx extra raw acc ∧ dest = AccountView.dataPtr acc ∧
      GovernInput.Image (input u) acc raw ∧ View u ctx extra (k :: prior) := by
  obtain ⟨k,raw,hit⟩ := PlacementTickPage.page h.view h.room op
  have answer := (key h.service).symm.trans hit.returned
  obtain ⟨acc,w,pick,image,view,_,run⟩ :=
    TickVisit.foundAt (h.visit k answer) hit.selected hit.size
      (fun acc => h.window raw acc hit.size)
  obtain ⟨valid,same,rfl⟩ := (run dest u).mp op
  exact ⟨k,raw,acc,answer,hit.selected,valid,pick,same,image,view⟩

theorem present (h : Ready v ctx r e ip rec layout extra prior) :
    (∃ dest u, Tick.page ctx r (ctx+240) v = .ok dest u) ↔
      Accepts e ip rec layout extra := by
  constructor
  · rintro ⟨dest,u,op⟩
    obtain ⟨k,raw,_,answer,hit,valid,_⟩ := selected h op
    exact ⟨k,raw,answer,hit,valid⟩
  · rintro ⟨k,raw,answer,hit,valid⟩
    have record := valid.1
    simp only [Governance.record,RiskWire.schema,Bool.and_eq_true,beq_iff_eq] at record
    have size : raw.data.length = 4393 := record.1.1.1.2
    obtain ⟨acc,w,_,_,_,_,run⟩ := TickVisit.foundAt (h.visit k answer) hit size
      (fun acc => h.window raw acc size)
    exact ⟨_,_,(run _ _).mpr ⟨valid,rfl,rfl⟩⟩

theorem decision (h : Input s t ctx r a l ip layout held extra prior)
    (rt : target ip = 1 → Runtime t ctx r a l e ip rec layout extra) :
    (∃ u, plan ctx r a l t = .ok () u) ↔
      Valid ip layout ∧ capacity t r ∧ (target ip = 1 → Accepts e ip rec layout extra) := by
  rw [CancelMovementResult.admittedPlan h]
  constructor
  · rintro ⟨valid,seq,call⟩
    refine ⟨valid,seq,?_⟩
    intro live
    have src := CancelMovementSlot.source h.source h.change
    obtain ⟨v,op⟩ := (CancelMovementMember.decision src h.scale).1.mpr
      ((CancelMovementResult.valid h).mpr valid)
    exact (present (ready h (rt live) live op)).mp (call live v op)
  · rintro ⟨valid,seq,accept⟩
    exact ⟨valid,seq,fun live _ op => (present (ready h (rt live) live op)).mpr (accept live)⟩

/-- The exact page selected on the successful branch, including its
serialized cursor, consumed account bit, header and stamped pointer. -/
theorem routed (h : Input s t ctx r a l ip layout held extra prior)
    (rt : Runtime t ctx r a l e ip rec layout extra) (live : target ip = 1)
    (ok : plan ctx r a l t = .ok () u) :
    ∃ v k raw acc, prepare ctx a l t = .ok () v ∧
      Venue.Tick.pageKey e layout (shard rec) (site ip layout) = some k ∧
      TickHeader.accepts e raw layout (shard rec) (site ip layout) ∧
      TickVisit.Selected v ctx extra raw acc ∧ u.readU64 (ctx+416) = AccountView.dataPtr acc ∧
      Arrival u ctx ip layout extra prior k raw := by
  have src := CancelMovementSlot.source h.source h.change
  obtain ⟨_,_,eq,same⟩ := CancelMovementBranch.mapping h.source.data h.source.size h.change
  have active := eq.trans live
  obtain ⟨v,op,out,find,_⟩ := (CancelMovementPlan.result src h.scale).mp ok
  rw [lookup,ite_eq_left active] at find
  obtain ⟨ptr,w,call,rfl⟩ := CancelMovementPlan.visited.mp find
  have bank := ready h rt live op
  obtain ⟨k,raw,acc,key,sel,header,picked,addr,_⟩ := selected bank call
  obtain ⟨k',row,read⟩ := PlacementTickPage.page bank.view bank.room call
  have agree : k' = k := Option.some.inj
    (read.returned.symm.trans ((CancelMovementPage.key bank.service).trans key))
  subst k'
  have equal : row = raw := Option.some.inj (read.selected.symm.trans sel)
  subst row
  have hit := (pageFrame bank.view h.hi read (out.live active).2).2.2.2
  exact ⟨v,k,raw,acc,op,key,header,picked,(MemBytes.readU64_writeU64_self ..).trans addr,
    CancelMovementResult.sameArrival hit same⟩

end Program.CancelMovementPage
