import LaneCashPageSize

namespace Program.LaneCashPageRule
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open LaneCashWire (Accounts)
open LaneCashPrior (origin shard generation)
open LaneCashIdle (inactive)
open Governance (Env)
open LaneCashPriorImage (loc)
variable {s : SvmState} {ctx r l c : Ptr} {a : Accounts} {rows : List Raw} {older : List Key}
    {e : Env} {raw : Raw} {k : Key} {left cell : Venue.Tick.Cell}

def Envelope (e : Env) (a : Accounts) (rows : List Raw) :=
  ∀ raw ∈ rows, ∀ l : Venue.Tick.Location,
    TickHeader.accepts e raw a.layout (shard a) l → l.offset < 64 →
    Venue.Tick.envelope (TickCell.entry raw l.offset) = true

theorem acceptable (ok : Venue.Tick.remove cell (origin a) (generation a) = some left)
    (lim : Venue.Tick.envelope cell = true) :
    TickInspect.valid cell (origin a).q ∧ cell.generation = generation a ∧ 0 < cell.count := by
  simp [Venue.Tick.remove,guard,Option.bind_eq_some_iff] at ok
  obtain ⟨⟨consistent,backed,count,gen,_,same,_⟩,_⟩ := ok
  refine ⟨⟨consistent,?_,backed,lim⟩,gen,count⟩
  intro _
  rw [← Int.sign_eq_neg_one_iff_neg,same,Int.sign_eq_neg_one_iff_neg]

theorem hit (h : TickVisit.Inputs s ctx r (ctx+240) e a.execution a.layout (loc a) rows older k)
    (found : Venue.Tick.find e a.layout (shard a) (loc a) rows = some (raw,cell)) :
    RiskWire.lookup rows k = some raw ∧ raw.data.length = 4393 ∧
      TickHeader.accepts e raw a.layout (shard a) (loc a) ∧
      cell = TickCell.entry raw (loc a).offset := by
  have key : Venue.Tick.pageKey e a.layout (shard a) (loc a) = some k := TickOldCell.key h
  simp [Venue.Tick.find,key,Option.bind_eq_some_iff] at found
  obtain ⟨sel,ok⟩ := found
  have offset : (loc a).offset < 64 := (Venue.Tick.splitTick ..).1
  obtain ⟨hdr,_,eq⟩ := (TickCell.host h.signed offset cell).mp ok
  have schema := hdr.1
  simp only [Governance.record,RiskWire.schema,Bool.and_eq_true,beq_iff_eq] at schema
  exact ⟨sel,schema.1.1.1.2,hdr,eq⟩

theorem required (h : TickVisit.Inputs s ctx r (ctx+240) e a.execution a.layout (loc a) rows older k)
    (on : ¬inactive a) (lim : Envelope e a rows) (ok : LaneCashPrior.valid e a rows) :
    ∃ raw, RiskWire.lookup rows k = some raw ∧ raw.data.length = 4393 ∧
      TickOldCell.prior e a.execution a.layout (loc a) rows raw (origin a).q (generation a) := by
  obtain ⟨off,nz,_⟩ := LaneCashIndex.live on
  obtain ⟨_,_,_,_,page,c,d,found,move,_⟩ := LaneCashPrior.live ok off nz
  obtain ⟨sel,size,header,id⟩ := hit h found
  have cap := lim page (RiskWire.lookup_bound sel).1 _ header (Venue.Tick.splitTick ..).1
  rw [← id] at cap
  exact ⟨page,sel,size,c,found,acceptable move cap⟩

end Program.LaneCashPageRule
