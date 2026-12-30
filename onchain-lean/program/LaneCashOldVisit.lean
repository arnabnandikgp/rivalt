import LaneCashPriorCell

namespace Program.LaneCashOldVisit
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open LaneCashWire (Accounts)
open LaneCashPrior (shard)
open Governance (Env field)
open LaneCashPriorImage (loc)
open TickOldCell (saved)
open LaneCashIndex (Indexed)
open LaneCashPageTrace (Range)
open CollectTable (input)
open LaneCashPageRule (Envelope)
open LaneCashLeg (spent)
open LaneCashPast (start)
open CollectPoolLocator (Layout Located)
open LaneCashBank (Bank)
open LaneCashPriorCell (Visit)
open TickAddress (buffer search)
variable {s t u w : SvmState} {ctx ip r layout acc m : Ptr} {a : Accounts} {rows : List Raw}
    {e : Env} {raw : Raw} {k : Key} {l : Venue.Tick.Location} {D : Layout}

def Response (s : SvmState) (ctx r m : Ptr) (e : Env) (a : Accounts)
    (l : Venue.Tick.Location) (k : Key) :=
  Address.result (search s ctx r m) (buffer s+88) = some k ∧
  ∀ u, search s ctx r m = .ok 0 u →
    e.derive (TickHeader.seeds a.layout (shard a) l) = some (k,u.readU8 (buffer s+120))

structure Reached (s w t : SvmState) (ctx ip r layout : Ptr) (a : Accounts) : Prop where
  op : start ip s = .ok () w
  frame : GovernInput.Frame s w (spent s ip)
  index : Indexed w t ctx ip r layout a
  made : LaneCashPriorImage.make ctx ip layout w w = .ok () t

structure Service (s : SvmState) (ctx ip r layout : Ptr) (a : Accounts)
    (e : Env) (rows : List Raw) : Prop where
  id : Address.Stored (input s) (s.readU64 ctx) e.runtime.clearing
  high : 0x400000000 ≤ r.toNat
  link : field a.execution 75 4 = field a.layout 42 4
  initial : Envelope e a rows
  room : 624 ≤ s.stackSp.toNat
  call : ∀ w t, Reached s w t ctx ip r layout a →
    ∃ k, Response (saved t ctx r) ctx r (ctx+240) e a (loc a) k ∧ Range s rows k

theorem depth (h : Reached s w t ctx ip r layout a) (room : 624 ≤ s.stackSp.toNat) :
    480 ≤ t.stackSp.toNat := by
  have used : spent s ip ≤ 48 := by unfold spent CollectPosition.used;split <;> decide
  have first := h.frame.level
  have next := h.index.frame.level
  omega

theorem loaded (h : Reached s w t ctx ip r layout a) (svc : Service s ctx ip r layout a e rows)
    (bank : Bank D s ctx rows []) :
    ∃ k, Visit t ctx r a e rows k ∧ Range (saved t ctx r) rows k ∧
      Located D.ptr ((saved t ctx r).readU64 (ctx+152)) rows := by
  obtain ⟨k,resp,cap⟩ := svc.call w t h
  have hi := bank.low
  have lo := bank.view.lo
  have pos : (ctx+240).toNat = ctx.toNat+240 := u64_add_ofNat_toNat_noWrap (k:=240) (by omega)
  have step := CollectView.advance bank.view h.frame
  obtain ⟨fr,bytes⟩ := BankReleaseLive.generation h.index.frame (by omega) r h.index.bytes
  obtain ⟨tab,pid,stable⟩ := BankReleaseLive.table fr step (by omega)
  have all : CollectSearch.Stable s (saved t ctx r) :=
    fun j ge => (stable j ge).trans (h.frame.keep j (by omega))
  have src : (saved t ctx r).readU64 ctx = s.readU64 ctx :=
    pid.trans (MemBytes.readU64_of_mem_eq (by omega) (fun j ge _ => h.frame.keep j (Nat.le_trans lo ge)))
  have cursor : (saved t ctx r).readU64 (ctx+152) = s.readU64 (ctx+152) := by
    have off : (ctx+152).toNat = ctx.toNat+152 := u64_add_ofNat_toNat_noWrap (k:=152) (by omega)
    have dep := h.frame.level
    exact MemBytes.readU64_of_mem_eq (by omega) (fun j ge lt =>
      (fr.keep j (by omega) (.inl (by omega))).trans (h.frame.keep j (by omega)))
  have high := svc.high
  have dep := depth h svc.room
  refine ⟨k,⟨tab,show 128 ≤ t.stackSp.toNat by omega,?_,?_,high,h.index.source.shape.execution,
    svc.link,bytes,by omega,h.index.range,resp.1,resp.2⟩,?_,by rw [cursor];exact bank.atPtr⟩
  · rw [src];exact CollectProgress.held all svc.id
  · exact FundEvent.move h.index.source.record (fun j ge _ => stable j (by omega))
  · intro raw sel acc im
    exact cap raw sel acc (CollectTable.moved (fun j ge => (all j ge).symm) im)

end Program.LaneCashOldVisit
