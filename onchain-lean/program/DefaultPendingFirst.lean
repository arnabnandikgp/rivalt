import DefaultPendingSpace
import DefaultPendingPolicy
import DefaultPendingPlan
import AdlPermitTerminal

namespace Program.DefaultPendingFirst
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open CashAccounts hiding Runtime
open OrderRule (Row)
open AccountView (keyPtr ownerPtr dataPtr)
open Governance (field asBytes)
open StartRule (Runtime)
open DefaultPendingRule
open DefaultPendingWire (Slots headers slots)
open BankSlot (Slot)
variable {s t u v : SvmState} {q : Slots} {b : Bundle} {rt : Runtime}
    {p len : Ptr} {xs : List SerializedAccSpec} {msg : Bytes} {rest : List Row}
open DefaultPendingFields (Data Width)
open DefaultPendingPlan (admitCase)
open FundChunk (Chunk)
open CollectSequence (bind)
variable {slot : UInt64} {k : UInt8} {d : Ptr}
open AdlPermitTerminal (left right)
open DefaultPendingSpace (Layout)

def preamble (b : Bundle) (k : UInt8) :=
  encode 8 0x1a9593cbca88e89e ++ [7,k] ++ address b.d ++ mid b ++
    incident b.risk.raw ++ address b.ip

theorem first (im : Data s q b) (w : Width b) (lay : Layout q b)
    (ix : BytesAt s q.ix msg) (len : 16 ≤ msg.length)
    (ok : preview msg b.risk.raw) (k : UInt8) :
    ∃ t, DefaultPending.firstCase q.d q.m (dataPtr q.risk) q.ip q.dst q.ix k s = .ok () t ∧
      Chunk s t (dataPtr q.dst) 94 (preamble b k) := by
  have last := lay.last
  have := q.ix.toNat_lt
  have owner := lay.owner
  have dst := lay.target
  have key := lay.key
  have lo := lay.riskBeforeKey
  obtain ⟨_,dk,dr⟩ := lay.d
  obtain ⟨_,ik,ir⟩ := lay.ip
  have mr := lay.m.right
  have mw := w.m
  have rw := w.risk
  have start := StartWrite.beginRecord s (dataPtr q.dst) 0x1a9593cbca88e89e k (by omega)
  obtain ⟨u,o1,c1⟩ := MakerInitSpan.append start im.d.key.bytes 32 (width ..) (by decide)
    (by omega) (.inr (by omega))
  obtain ⟨v,o2,c2⟩ := left c1 im.m.bytes (by omega) (by omega) 42 4 (by omega)
  obtain ⟨z,o3,c3⟩ := right c2 ix (by omega) 8 8 len
  have risk := c3.keep im.risk.bytes (.inr (by omega))
  have status : z.readU8 (dataPtr q.risk+213) = byte b.risk.raw 213 := AccountImage.asByte risk 213 (by omega)
  have rev : z.readU64 (dataPtr q.risk+214) = word b.risk.raw 214 := OwnerRead.wordAt risk 214 (by omega)
  have off : (dataPtr q.dst+54).toNat = (dataPtr q.dst).toNat+54 :=
    u64_add_ofNat_toNat_noWrap (k:=54) (by omega)
  let r := DefaultPending.next (byte b.risk.raw 213) (word b.risk.raw 214)
  let y := z.writeU64 (dataPtr q.dst+54) r
  have c4 := c3.join (FundChunk.word z (dataPtr q.dst+54) r (by omega)) rfl (by omega)
  obtain ⟨t,o5,c5⟩ := MakerInitSpan.append c4 im.ip.key.bytes 32 (width ..) (by decide)
    (by omega) (.inr (by omega))
  refine ⟨t,?_,?_⟩
  · rw [DefaultPending.firstCase]
    refine (bind_ok_iff ..).mpr ⟨(),(((s.writeU64 (dataPtr q.dst) 0x1a9593cbca88e89e).writeU8
      (dataPtr q.dst+8) 7).writeU8 (dataPtr q.dst+9) k),?_,?_⟩
    · simp only [Create.init,Bind.bind,SolanaM.bind,storeU64,rawStoreU64,
        storeU8,rawStoreU8,UInt64.add_zero]
    refine (bind_ok_iff ..).mpr ⟨(),u,o1,?_⟩
    refine (bind_ok_iff ..).mpr ⟨(),v,o2,?_⟩
    refine (bind_ok_iff ..).mpr ⟨(),z,o3,?_⟩
    rw [bind (RouteRule.byteLoad ..),bind (RouteRule.wordLoad ..),status,rev]
    exact (bind_ok_iff ..).mpr ⟨(),y,rfl,o5⟩
  · have eq : r.toNat = advance b.risk.raw 214 := DefaultPendingPolicy.next _ _ ok.2.1
    rw [eq,DefaultPendingPolicy.epoch (b:=b) ok len] at c5
    simp only [preamble,incident,List.append_assoc] at c5 ⊢
    exact c5

end Program.DefaultPendingFirst
