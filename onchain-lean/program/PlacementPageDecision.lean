import PlacementPageSlot

namespace Program.PlacementPageDecision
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

def Eligible (e : Governance.Env) (rec layout : Raw) (loc : Venue.Tick.Location) (extra : List Raw)
    (k : Key) (q : Int) (g : Nat) :=
  ∃ raw, RiskWire.lookup extra k = some raw ∧ TickOldCell.prior e rec layout loc extra raw q g

theorem width (h : TickVisit.Inputs w ctx r (ctx+240) e rec layout loc (rest s p xs) prior k)
    (sel : RiskWire.lookup (rest s p xs) k = some raw) (off : loc.offset < 64)
    {q : Int} {g : Nat} (ok : TickOldCell.prior e rec layout loc (rest s p xs) raw q g) :
    raw.data.length = 4393 := by
  have record := ((TickOldCell.host h sel off q g).mp ok).1.1
  simp only [Governance.record,RiskWire.schema,Bool.and_eq_true,beq_iff_eq] at record
  exact record.1.1.1.2

variable (bank : BankObserved.Input s p xs len) (tail : Tail xs keys)
    (fr : Frame s (saved t ctx r) n) (high : ctx.toNat+424 ≤ 0x400000000)
    (start : (saved t ctx r).readU64 (ctx+152) = accPtr p xs 10)
    (off : loc.offset < 64) (room : 240 ≤ t.stackSp.toNat)
    (h : TickVisit.Inputs (saved t ctx r) ctx r (ctx+240) e rec layout loc (rest s p xs) prior k)
include bank tail fr high start off room h

theorem found (sel : RiskWire.lookup (rest s p xs) k = some raw) (sz : raw.data.length = 4393) :
    ∃ acc v, Slot s p xs raw acc ∧
      Image (input v) acc raw ∧ View v ctx (rest s p xs) (k :: prior) ∧
      CollectView.Effect (saved t ctx r) v ctx 240 ∧
      ∀ u, loaded ctx r (ctx+240) t = .ok () u ↔
        TickOldCell.prior e rec layout loc (rest s p xs) raw (signLot t (ctx+240))
          (t.readU64 (r+100)).toNat ∧ u = v.writeU64 (ctx+416) (dataPtr acc) := by
  obtain ⟨acc,v,selected,rest⟩ := TickOldCell.foundAt h sel sz
    (fun _ chosen _ => PlacementPageSlot.room bank tail
      (PlacementPageSlot.selected bank fr h.view.lo high start chosen) sz) off room (by omega)
  exact ⟨acc,v,PlacementPageSlot.selected bank fr h.view.lo high start selected,rest⟩

theorem accepted (ok : loaded ctx r (ctx+240) t = .ok () u) :
    ∃ raw acc, RiskWire.lookup (rest s p xs) k = some raw ∧ Slot s p xs raw acc ∧
      TickOldCell.prior e rec layout loc (rest s p xs) raw (signLot t (ctx+240))
        (t.readU64 (r+100)).toNat ∧ u.readU64 (ctx+416) = dataPtr acc ∧
      Image (input u) acc raw ∧ View u ctx (rest s p xs) (k :: prior) := by
  obtain ⟨a,v,_,_,page,_⟩ := (TickPriorPage.cell ..).mp ok
  obtain ⟨key,row,read⟩ := PlacementTickPage.page h.view h.room page
  have eq := read.returned.symm.trans h.key
  obtain rfl := Option.some.inj eq
  obtain ⟨acc,z,slot,im,marked,_,run⟩ :=
    found bank tail fr high start off room h read.selected read.size
  obtain ⟨host,rfl⟩ := (run _).mp ok
  have step := PlacementMemberKeep.pointer z ctx (dataPtr acc) high
  have stable := PlacementMemberKeep.below step marked.lo
  exact ⟨row,acc,read.selected,slot,host,SvmState.readU64_writeU64_same ..,
    CollectTable.moved (fun j ge => stable.keep j (by omega)) im,
    PlacementMemberKeep.view marked high step⟩

theorem decision :
    (∃ u, loaded ctx r (ctx+240) t = .ok () u) ↔ Eligible e rec layout loc (rest s p xs) k
      (signLot t (ctx+240)) (t.readU64 (r+100)).toNat := by
  constructor
  · rintro ⟨u,ok⟩
    obtain ⟨row,_,hit,_,host,_⟩ := accepted bank tail fr high start off room h ok
    exact ⟨row,hit,host⟩
  · rintro ⟨row,sel,host⟩
    obtain ⟨_,_,_,_,_,_,run⟩ := found bank tail fr high start off room h sel (width h sel off host)
    exact ⟨_,(run _).mpr ⟨host,rfl⟩⟩

end Program.PlacementPageDecision
