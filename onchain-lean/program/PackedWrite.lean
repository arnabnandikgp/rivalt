import PackedDecoded

namespace Program.PackedWrite
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open OrderRule (Row)
open PackedPlan (number created)
open Governance (asBytes)
open AccountView (keyPtr dataPtr)
open FundChunk (Chunk)
variable {s t u v w post : SvmState} {x m pos y p ix : Ptr} {a b c : Row} {msg : Bytes}
    {bump : UInt8}

theorem first (s : SvmState) (p : Ptr) (bump : UInt8) (fit : p.toNat+10 ≤ 2^64) :
    Chunk s (((s.writeU64 p 0xcb1bdbbd451a106e).writeU8 (p+8) 1).writeU8 (p+9) bump)
      p 10 [110,16,26,69,189,219,27,203,1,bump] := by
  have w := FundChunk.word s p 0xcb1bdbbd451a106e (by omega)
  have v := w.join (FundChunk.byte _ (p+8) 1) rfl (by omega)
  exact v.join (FundChunk.byte _ (p+9) bump) rfl (by omega)

theorem field (wide : 9 ≤ msg.length) : MakerInitRule.part msg 8 1 = [number msg] := by
  rw [MakerInitRule.part,List.take_one,List.head?_drop,number,List.getElem?_eq_getElem (by omega)]
  rfl

structure Sources (s : SvmState) (x m pos y ix : Ptr) (a b c : Row) (msg : Bytes) : Prop where
  payer : BytesAt s (keyPtr x) (asBytes a.raw.account.key)
  margin : BytesAt s (keyPtr m) (asBytes b.raw.account.key)
  position : BytesAt s (keyPtr pos) (asBytes c.raw.account.key)
  first : (keyPtr x).toNat + 32 ≤ (dataPtr y).toNat
  second : (keyPtr m).toNat + 32 ≤ (dataPtr y).toNat
  third : (keyPtr pos).toNat + 32 ≤ (dataPtr y).toNat
  blank : BytesAt s (dataPtr y) (List.replicate 6349 0)
  signed : BytesAt s ix msg
  wide : 9 ≤ msg.length
  last : (dataPtr y).toNat+6349 ≤ ix.toNat

theorem written (q : Sources s x m pos y ix a b c msg) (bump : UInt8) :
    ∃ t, PackedStart.write x m pos y ix bump s = .ok () t ∧
      Chunk s t (dataPtr y) 6349 (created a b c msg bump) := by
  have limit := ix.toNat_lt
  have hi := q.last
  have h := first s (dataPtr y) bump (by omega)
  obtain ⟨u,ma,one⟩ := MakerInitSpan.append h q.margin 32 (width ..) (by decide) (by omega) (.inr q.second)
  obtain ⟨v,ip,two⟩ := MakerInitSpan.append one q.position 32 (width ..) (by decide) (by omega) (.inr q.third)
  obtain ⟨w,who,three⟩ := MakerInitSpan.append two q.payer 32 (width ..) (by decide) (by omega) (.inr q.first)
  obtain ⟨post,ixOk,four⟩ := MakerInitSpan.field three q.signed 8 1 q.wide (by omega)
  rw [field q.wide] at four
  refine ⟨post,?_,StartWrite.vacant (i := 107) (n := 6242) q.blank four (by decide)⟩
  simp only [PackedStart.write,Bind.bind,SolanaM.bind,storeU64,rawStoreU64,
    storeU8,rawStoreU8,UInt64.add_zero]
  change memcpy (dataPtr y+10) (keyPtr m) 32 _ = .ok () u at ma
  change memcpy (dataPtr y+42) (keyPtr pos) 32 u = .ok () v at ip
  change memcpy (dataPtr y+74) (keyPtr x) 32 v = .ok () w at who
  simp only [ma,ip,who]
  exact ixOk

end Program.PackedWrite
