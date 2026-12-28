import CollectAllocate

namespace Program.CollectBoot
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage
open CollectSearch CollectLookup CollectMask OwnerEvents GovernInput
open CollectTable
open CollectView
open CollectVisit CollectSelected Governance
open CollectPath
open CollectSequence
open CollectState
open CollectRiskFind CollectSerialized CollectPortfolio
open CollectSite Portfolio WideMemory
open WideDivide (pack)
open CollectProgress
open CollectSlot
open CollectGroup
open CollectRows
open CollectPrefix
open ObserveTime
open CollectReset
open CashAccountsRead
open CollectAllocate

/-! Starting from the post-admission margin and token header, derive
the next cursor, the context and the initial values for the four groups. -/
structure Inputs (s : SvmState) (p : Slots) (b : Book) (count : Ptr) : Prop where
  ctx : b.ctx = base s
  marginPtr : b.p = AccountView.dataPtr p.m
  id : Address.Stored (input s) p.pid b.e.runtime.clearing
  domain : Address.Stored (input s) (AccountView.keyPtr p.d) b.c.domain.key
  margin : BytesAt s b.p b.m.data
  size : b.m.data.length = 1698
  above : 0x400000000 ≤ b.p.toNat
  cap : Wire.read b.m.data 150 4 ≤ 16
  slot : s.slot.toNat = b.e.clock.slot
  now : s.unixTimestamp.toBitVec.toInt = b.e.clock.time
  count : count.toNat = 9+b.xs.length
  distinct : (b.xs.map (·.account.key)).Nodup
  max : b.xs.length ≤ 64
  token : ∃ tok, Entry s p.tok tok ∧ Table s (following p.tok tok) b.xs
  space : 1440+304*Wire.read b.m.data 150 4 ≤ s.stackSp.toNat
  low : s.stackSp.toNat ≤ 0x400000000
  align : s.stackSp.toNat%8 = 0

structure Started (s t : SvmState) (p : Slots) (b : Book) : Prop where
  site : Site t b.ctx b.p b.e b.c b.m b.xs []
  empty : CollectReset.Empty t b.ctx
  pointers : Pointers t b.ctx p
  frame : Frame s t 1440
  cursor : ∃ tok, Entry s p.tok tok ∧ t.readU64 (b.ctx+152) = following p.tok tok

variable {b : Book} {s t y : SvmState} {i j k n : Nat} {rows : List Row}
    {x : Row} {used : List Key}
variable {p : Slots} {count l amount : Ptr}

theorem next {tok : Raw} (entry : Entry s p.tok tok) (fr : Frame s t 1440)
    (low : s.stackSp.toNat ≤ 0x400000000) :
    AccountView.nextCursor p.tok t = .ok (following p.tok tok) t := by
  have ge := entry.low
  have le := entry.high
  have marker : t.readU8 p.tok = ABI.nonDupMarker :=
    (fr.keep p.tok (by omega)).trans entry.marker
  have pos : (p.tok+ABI.accDataLenOffset).toNat = p.tok.toNat+80 :=
    u64_add_ofNat_toNat_noWrap (k := 80) (by omega)
  have length : t.readU64 (p.tok+ABI.accDataLenOffset) =
      s.readU64 (p.tok+ABI.accDataLenOffset) :=
    MemBytes.readU64_of_mem_eq (by omega) (fun j a _ => fr.keep j (by omega))
  apply (nextCursor_ok_iff ..).mpr
  rw [marker,length,entry.length,ite_eq_left (by simp)]
  exact ⟨rfl,rfl⟩

theorem started (h : Inputs s p b count)
    (init : CollectStart.Initialized (prepare s p) t b.ctx b.e.clock b.xs)
    {tok : Raw} (entry : Entry s p.tok tok) (atStart : t.readU64 (b.ctx+152) = following p.tok tok) :
    Started s t p b := by
  have room := h.space
  have bound := h.low
  have addr : b.ctx.toNat+1440 = s.stackSp.toNat := by rw [h.ctx];exact CollectAllocate.position (by omega)
  obtain ⟨ptr,fr⟩ := pointers p (s := s) (by omega)
  rw [← h.ctx] at ptr
  have word (off : Ptr) (small : off.toNat ≤ 16) :
      t.readU64 (b.ctx+off) = (prepare s p).readU64 (b.ctx+off) := by
    have pos : (b.ctx+off).toNat = b.ctx.toNat+off.toNat := u64_add_toNat_noWrap (by omega)
    exact MemBytes.readU64_of_mem_eq (by omega)
      (fun j _ lt => init.keep j (.inl (by omega)))
  have pid : t.readU64 b.ctx = p.pid := by
    have atZero := word 0 (by decide)
    rw [UInt64.add_zero] at atZero
    exact atZero.trans ptr.program
  have dom := (word 8 (by decide)).trans ptr.domain
  have keep (j : Ptr) (ge : s.stackSp.toNat ≤ j.toNat) : t.mem j = s.mem j :=
    (init.keep j (.inr (by omega))).trans (fr.keep _ ge)
  have stable : Stable s t := fun j ge => keep j (by omega)
  have hi := h.above
  refine ⟨⟨init.view,?_,?_,init.time,FundEvent.move h.margin (fun j lo _ => stable j (by omega)),
    h.size,hi⟩,init.empty,⟨pid,dom,(word 16 (by decide)).trans ptr.margin⟩,
    ⟨by rw [init.level];exact fr.level,keep,init.trace.trans fr.trace⟩,tok,entry,atStart⟩
  · rw [pid];exact held stable h.id
  · rw [dom];exact held stable h.domain

theorem opened (h : Inputs s p b count) (amount n : Ptr) :
    ∃ t, active p amount count n s = Collect.cross b.ctx b.p (AccountView.dataPtr p.l) amount n t ∧
      Started s t p b := by
  obtain ⟨tok,entry,tab⟩ := h.token
  have room := h.space
  have low := h.low
  have align := h.align
  have addr : b.ctx.toNat+1440 = s.stackSp.toNat := by rw [h.ctx];exact CollectAllocate.position (by omega)
  have fr := (pointers p (s := s) (by omega)).2
  have stable : Stable s (prepare s p) := fun j ge => fr.keep j (by omega)
  have step := next entry fr low
  have size := h.count
  have number : (count-9).toNat = b.xs.length := by
    have nine : (9:Ptr).toNat = 9 := rfl
    rw [UInt64.toNat_sub_of_le count 9 (UInt64.le_iff_toNat_le.mpr (by omega)),nine]
    omega
  have level : (prepare s p).stackSp = b.ctx := h.ctx.symm
  obtain ⟨t,op,init,cursor⟩ := CollectStart.start (ctx := b.ctx) (c := b.e.clock) (unchanged stable tab)
    number h.distinct h.max (by rw [level];omega) (by omega) (by omega) h.slot h.now
  refine ⟨t,?_,started h init entry cursor⟩
  have alloc := allocated s p
  rw [← h.ctx] at alloc
  rw [active,CollectSequence.bind alloc,CollectSequence.bind step,CollectSequence.bind op,h.marginPtr]

end Program.CollectBoot
