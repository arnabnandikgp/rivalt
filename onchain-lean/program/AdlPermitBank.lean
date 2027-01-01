import AdlPermitStored
import JournalOpenRent

namespace Program.AdlPermitBank
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open CashAccounts hiding Runtime
open OrderRule (Row)
open AccountView (keyPtr ownerPtr dataPtr)
open Governance (field asBytes)
open StartRule (Runtime)
open AdlPermitRule
open AdlPermitWire (Slots headers slots)
open BankSlot (Slot)
variable {s t u v : SvmState} {q : Slots} {b : Bundle} {rt : Runtime}
    {p len : Ptr} {xs : List SerializedAccSpec} {msg : Bytes} {rest : List Row}
open AdlPermitFields (Data Width)
open AdlPermitPlan (admitCase)
open FundChunk (Chunk)
open CollectSequence (bind)
variable {slot : UInt64} {k : UInt8} {d : Ptr}
open AdlPermitSpace (Layout)
open AdlPermitHeader (Images)
open AdlPermitAllocation (System Staged args)
open BankSetupSearch (base)
open BankWire (message)
open AdlPermitStored (Written)
variable {all : List Row}

/-- External address and System services for the actual seed and account
buffers, plus the live clock and page lookup after successful creation. -/
structure Service (s : SvmState) (q : Slots) (rt : Runtime) (msg : Bytes)
    (b : Bundle) (rest : List Row) : Prop where
  find : rt.find (seeds b msg) =
    CreateFind.result (base s) (CreateSingle.search (args s q) (base s) 4 q.pid)
  payment : ∀ k, rt.find (seeds b msg) = some (b.dst.raw.account.key,k) →
    ∀ w, CreateSingle.search (args s q) (base s) 4 q.pid = .ok 0 w →
    MarketReservesPay.Bank s (CreateFind.finish w (base s) 4) q.g q.dst q.sys q.pid 208 (base s)
      rt b.g b.dst b.sys rt.env.program
  after : ∀ k t, AdlPermitWire.allocate q s = .ok k t → AdlPermitBody.Service t q rt s.slot b rest

structure Bank (s : SvmState) (p len : Ptr) (xs : List SerializedAccSpec) (rt : Runtime)
    (all : List Row) : Prop where
  input : StartInput.Input s p len xs rt all
  rate : s.rent.lamportsPerByteYear.toNat = rt.rate
  service : ∀ b rest, all = rows b rest → selected (message s p xs len) →
    distinct b → header rt b → Service s (slots p xs len) rt (message s p xs len) b rest

theorem system (h : Service s q rt msg b rest) (im : Images s q rt b)
    (lay : Layout q b) (room : 160 ≤ s.stackSp.toNat) : System s q rt msg b := by
  have scratch := AdlPermitAllocation.scratch room q
  have lo := im.dst.info.above
  have endAt := lay.last
  have lim := q.ix.toNat_lt
  have pos := lay.balance
  have dest := lay.target
  refine ⟨⟨scratch,by decide,im.dst.info.address,h.find⟩,?_,h.payment⟩
  exact (MemBytes.readU64_of_mem_eq (by omega)
    (fun j _ _ => scratch.keep.keep j (by omega))).trans im.dst.balance

theorem inputs (h : StartInput.Input s p len xs rt (rows b rest)) (diff : distinct b)
    (hd : header rt b) (stage : Staged s t (slots p xs len) rt b)
    (service : AdlPermitBody.Service t (slots p xs len) rt s.slot b rest) :
    AdlPermitBody.Input t (slots p xs len) rt s.slot (message s p xs len) b rest ∧
    AdlPermitPublish.Input t (slots p xs len) b (message s p xs len) := by
  have im := AdlPermitInput.images h ((AdlPermitInput.canonical h).mpr diff)
  have lay := AdlPermitSpace.layout h diff
  have high := BankLayout.instruction h.bank.wire h.bank.low
  have write := AdlPermitPublish.prepared im lay stage high.2.1 high.1
  have ready := AdlPermitRemaining.ready h diff stage
  have arity := h.count
  simp only [rows,List.length_cons] at arity
  have cap := h.bank.wire.lenLt64
  refine ⟨⟨service,write.data,AdlPermitFields.width hd,write.ix,BankWire.length ..,
    write.high,ready,by omega,?_⟩,write⟩
  intro short
  have top := AdlPermitRemaining.above h
  have right := lay.page
  have same := AdlPermitSpace.kept lay stage.2 _ top (by
    change (dataPtr (slots p xs len).dst).toNat+208 ≤ (slots p xs len).first.toNat;omega)
  change t.mem (slots p xs len).first = s.mem (slots p xs len).first at same
  unfold AdlPermitWitnessed.Exact
  rw [same]
  exact AdlPermitRemaining.disjoint h diff short

theorem count (h : StartInput.Input s p len xs rt (rows b rest)) :
    UInt64.ofNat xs.length - 13 = UInt64.ofNat rest.length := by
  have arity := h.count
  simp only [rows,List.length_cons] at arity
  rw [show xs.length = rest.length+13 by omega,UInt64.ofNat_add,
    show UInt64.ofNat 13 = 13 by rfl,UInt64.add_sub_cancel]

end Program.AdlPermitBank
