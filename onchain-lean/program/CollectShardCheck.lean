import CollectShard
import CollectState

namespace Program.CollectShardCheck
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage
open OwnerEvents GovernInput CollectTable CollectView CollectVisit CollectShard

/-! The account selected by key still has to be a writable pool
for this domain, market and settlement index zero. -/
def Valid (e : Env) (x : Raw) (domain : Key) (market : UInt32) :=
  x.account.writable = true ∧
  RiskWire.schema e.runtime x 88 [26,72,44,58,203,99,183,81] = true ∧
  key x 10 = domain ∧ Wire.read x.data 42 4 = market.toNat ∧ Wire.read x.data 46 2 = 0

theorem header (e : Env) (x : Raw) :
    Header e x 88 0x51b763cb3a2c481a ↔
    RiskWire.schema e.runtime x 88 [26,72,44,58,203,99,183,81] = true := by
  simp only [Header,RiskWire.schema,Bool.and_eq_true,beq_iff_eq,
    show (!x.executable) = true ↔ x.executable = false by cases x.executable <;> decide,
    show (88:Ptr).toNat = 88 by rfl,show encode 8 (0x51b763cb3a2c481a:Ptr).toNat =
      [26,72,44,58,203,99,183,81] by decide,and_assoc]

variable {s t : SvmState} {ctx slot acc : Ptr} {e : Env} {x : Raw} {domain : Key}
    {market : UInt32}

theorem checked (im : Image s acc x)
    (id : Address.Stored s (s.readU64 ctx) e.runtime.clearing)
    (dom : Address.Stored s (AccountView.keyPtr (s.readU64 (ctx+8))) domain)
    (mid : s.readU32 slot = market) (sz : x.data.length = 88) (p : Ptr) (t : SvmState) :
    CollectShard.inspect ctx slot acc s = .ok p t ↔
      Valid e x domain market ∧ p = AccountView.dataPtr acc ∧ t = s := by
  have recd := fun u => GovernInput.record (e := e) (t := u) im id 88 0x51b763cb3a2c481a
    sz (by omega)
  have w : (¬s.mem (acc+ABI.accIsWritableOffset) = 0) ↔ x.account.writable = true := im.writable
  have link : readPubkey s (AccountView.dataPtr acc+10) =
      readPubkey s (AccountView.keyPtr (s.readU64 (ctx+8))) ↔ key x 10 = domain :=
    GovernInput.linked im dom 10 (by omega)
  have index : s.readU32 (AccountView.dataPtr acc+42) = market ↔
      Wire.read x.data 42 4 = market.toNat := by
    rw [← UInt32.toNat_inj,← read32 im.bytes 42 (by omega)];rfl
  have zero : s.readU16 (AccountView.dataPtr acc+46) = 0 ↔ Wire.read x.data 46 2 = 0 := by
    rw [← UInt16.toNat_inj,← OwnerRead.read16 im.bytes 46 (by omega)];rfl
  simp [CollectShard.inspect,Valid,bind_ok_iff,OwnerContext.one,requireWritable_ok_iff,
    requireKeyEq_ok_iff,w,recd,header,link,loadU64,rawLoadU64,loadU32,rawLoadU32,
    loadU16,rawLoadU16,mid,and_assoc,-bind_pure_comp,require_ok_iff,pure_ok_iff,index,zero]

structure Links (s : SvmState) (ctx slot : Ptr) (e : Env) (domain : Key) (market : UInt32) : Prop where
  id : Address.Stored (input s) (s.readU64 ctx) e.runtime.clearing
  dom : Address.Stored (input s) (AccountView.keyPtr (s.readU64 (ctx+8))) domain
  mid : s.readU32 slot = market
  above : 0x400000000 ≤ slot.toNat
  endSlot : slot.toNat + 4 ≤ 2^64

variable {xs : List Raw} {used : List Key} {k : Key}

theorem linked (v : View s ctx xs used) (h : Links s ctx slot e domain market)
    (fr : Effect s t ctx 104) (im : Image (input t) acc x) (sz : x.data.length = 88)
    (p : Ptr) (u : SvmState) :
    CollectShard.inspect ctx slot acc t = .ok p u ↔
      Valid e x domain market ∧ p = AccountView.dataPtr acc ∧ u = t := by
  have lo := v.lo
  have hi := v.hi
  have level := fr.level
  have w : t.readU64 ctx = s.readU64 ctx :=
    MemBytes.readU64_of_mem_eq (by omega) (fun j ge lt => fr.keep j (by omega) (by omega))
  have pos : (ctx+8).toNat = ctx.toNat+8 := u64_add_ofNat_toNat_noWrap (k := 8) (by omega)
  have d : t.readU64 (ctx+8) = s.readU64 (ctx+8) :=
    MemBytes.readU64_of_mem_eq (by omega) (fun j ge lt => fr.keep j (by omega) (by omega))
  have mid : t.readU32 slot = s.readU32 slot := MemBytes.readU32_of_mem_eq h.endSlot
    (fun j ge _ => fr.above lo hi j (Nat.le_trans h.above ge))
  exact checked (CollectTable.image im (by omega))
    (by rw [w];exact CollectState.high v fr h.id) (by rw [d];exact CollectState.high v fr h.dom)
    (mid.trans h.mid) sz p u

theorem selected (v : View s ctx xs used) (h : Links s ctx slot e domain market)
    (room : 104 ≤ s.stackSp.toNat) (addr : Derived s ctx slot k)
    (sel : RiskWire.lookup xs k = some x) (sz : x.data.length = 88) :
    ∃ acc t, Image (input t) acc x ∧ View t ctx xs (k :: used) ∧ Effect s t ctx 104 ∧
      ∀ p u, Collect.shard ctx slot s = .ok p u ↔
        Valid e x domain market ∧ p = AccountView.dataPtr acc ∧ u = t := by
  obtain ⟨acc,t,step,im,next,fr⟩ := hit v room addr sel
  exact ⟨acc,t,im,next,fr,fun p u => by rw [step];exact linked v h fr im sz p u⟩

theorem decision (v : View s ctx xs used) (h : Links s ctx slot e domain market)
    (room : 104 ≤ s.stackSp.toNat) (addr : Derived s ctx slot k)
    (size : ∀ x, RiskWire.lookup xs k = some x → x.data.length = 88) :
    (∃ p u, Collect.shard ctx slot s = .ok p u) ↔
    ∃ x, RiskWire.lookup xs k = some x ∧ Valid e x domain market := by
  cases sel : RiskWire.lookup xs k with
  | none =>
    obtain ⟨_,no,_⟩ := CollectShard.missing v room addr sel
    simp [no]
  | some x =>
    obtain ⟨acc,t,_,_,_,iff⟩ := selected v h room addr sel (size x sel)
    simp [iff]

end Program.CollectShardCheck
