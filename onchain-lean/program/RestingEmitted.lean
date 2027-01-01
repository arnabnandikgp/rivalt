import RestingPayload

namespace Program.RestingEmitted
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open RestingPayload (payload tag copyTerms)
open FundBuffer (Source header headerBytes)
open EventBuffer (descriptor)
open CollectSequence (bind)
variable {s t : SvmState} {p row total : Ptr} {data : Bytes} {j : Nat}

theorem receipt (d : Source s row data) (wide : 197 ≤ data.length) (endAt : j+57 ≤ data.length)
    (room : 232 ≤ s.stackSp.toNat) (total : Ptr) :
    ∃ u, RestingSignal.emit row (row+UInt64.ofNat j) total s = .ok () u ∧
      GovernEmit.Emits s u (payload data j total) := by
  obtain ⟨t,op,h⟩ := FundBuffer.startHeader s 232 211 tag (by decide) (by decide) room
  obtain ⟨u,copy,g⟩ := RestingPayload.fields h d wide
  obtain ⟨v,o1,a⟩ := g.field d j 16 (by omega)
  obtain ⟨w,o2,b⟩ := a.field d (j+56) 1 endAt
  obtain ⟨z,o3,c⟩ := b.field d (j+32) 24 (by omega)
  let p := s.stackSp-232
  let dst := p+16+203
  have stored : storeU64 (p+16) 203 total z = .ok () (z.writeU64 dst total) := rfl
  have k := EventBuffer.wide c.frame dst total c.atEnd (by rw [c.length];decide)
  have final : EventBuffer.Sized 232 s (z.writeU64 dst total) p
      (descriptor p 211 ++ payload data j total) := by
    simp only [headerBytes,payload,MakerInitRule.part,List.append_assoc] at k ⊢
    exact k
  have logged := EventBuffer.finishAt 211 (by decide) final (RestingPayload.size wide endAt total)
  refine ⟨_,?_,OwnerEmit.loggedTrace _ final.trace,final.keeps⟩
  have cut : RestingSignal.emit row (row+UInt64.ofNat j) total = (do
      let y ← header 232 211 tag
      copyTerms y row
      memcpy (y+16+162) (row+UInt64.ofNat j) 16
      memcpy (y+16+178) (row+UInt64.ofNat j+56) 1
      memcpy (y+16+179) (row+UInt64.ofNat j+32) 24
      storeU64 (y+16) 203 total
      sysLogData y 1) := by
    simp only [RestingSignal.emit,header,copyTerms,GovernRole.assoc,CreateInvoke.pureBind,tag]
  rw [cut,bind op,bind copy]
  rw [UInt64.ofNat_add j 56,← UInt64.add_assoc] at o2
  rw [UInt64.ofNat_add j 32,← UInt64.add_assoc] at o3
  refine (bind_ok_iff ..).mpr ⟨(),_,o1,?_⟩
  refine (bind_ok_iff ..).mpr ⟨(),_,o2,?_⟩
  refine (bind_ok_iff ..).mpr ⟨(),_,o3,?_⟩
  exact (bind_ok_iff ..).mpr ⟨(),_,stored,logged⟩

end Program.RestingEmitted
