import BackstopExitTime
import BackstopExitHeader

namespace Program.BackstopExitWrite
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open CashAccounts hiding Runtime
open OrderRule (Row)
open StartRule (Runtime)
open AccountView (keyPtr dataPtr)
variable {s t u v w : SvmState} {p len pid ix tag size : Ptr} {xs : List SerializedAccSpec}
    {rt : Runtime} {msg : Bytes} {rows rest out : List Row}
open BackstopExitRule
variable {f : Fixed}
open BackstopExitHeader (Slots slots Images)
open StartInput (Input)
variable {q : Slots}
open FundChunk (Chunk)
open BackstopExitTime
variable {c : Raw} {now d : Ptr}

def fields (now : Int) (c : Raw) : Bytes :=
  encode 8 (deadline now c).toNat ++ [1] ++ encode 8 ((word c 119).toNat + 1)

theorem written (im : BytesAt s d c.data) (wide : 127 ≤ c.data.length)
    (ok : allowed now.toBitVec.toInt c) :
    ∃ t, BackstopExit.write d (now+word c 102) (word c 119+1) s = .ok () t ∧
      Chunk s t (d+110) 17 (fields now.toBitVec.toInt c) ∧
      BytesAt t d (updated now.toBitVec.toInt c) := by
  have fit := im.fits
  have start : (d+110).toNat = d.toNat+110 :=
    u64_add_ofNat_toNat_noWrap (k:=110) (by omega)
  have last : (d+119).toNat = d.toNat+119 :=
    u64_add_ofNat_toNat_noWrap (k:=119) (by omega)
  have x := FundChunk.word s (d+110) (now+word c 102) (by omega)
  have y := x.join (FundChunk.byte _ (d+118) 1)
    (by rw [UInt64.add_assoc];rfl) (by omega)
  have z := y.join (FundChunk.word _ (d+119) (word c 119+1) (by omega))
    (by rw [UInt64.add_assoc];rfl) (by omega)
  obtain ⟨time,seq⟩ := exactWords ok
  rw [time,seq] at z
  refine ⟨_,rfl,z,?_⟩
  have length : (fields now.toBitVec.toInt c).length = 17 := z.len
  have all := StoreImage.put im 110 (fields now.toBitVec.toInt c)
    (by rw [length];exact wide) (by rw [length];decide)
    z.write.data.data z.write.frame z.write.quiet
  have eq : Wire.put c.data 110 (fields now.toBitVec.toInt c) =
      updated now.toBitVec.toInt c := by
    unfold Wire.put
    rw [length]
    simp only [fields,updated,List.append_assoc]
  rw [eq] at all
  exact all.data

theorem sameLength (wide : 127 ≤ c.data.length) (time : Int) :
    (updated time c).length = c.data.length := by
  simp only [updated,List.length_append,List.length_take,List.length_drop,
    List.length_cons,List.length_nil,width]
  omega

theorem guardIff (im : BytesAt s d c.data) (wide : 127 ≤ c.data.length) (m k : Ptr) :
    BackstopExit.change m d k now s = .ok () t ↔
    allowed now.toBitVec.toInt c ∧
      ∃ u, BackstopExit.write d (now+word c 102) (word c 119+1) s = .ok () u ∧
        BackstopExit.emit m d k u = .ok () t := by
  have load (i : Nat) (hi : i+8 ≤ c.data.length) :
      loadU64 d (UInt64.ofNat i) s = .ok (word c i) s := by
    rw [← OwnerRead.wordAt im i hi];rfl
  have prior : loadU64 d 110 s = .ok (word c 110) s := load 110 (by omega)
  have cool : loadU64 d 102 s = .ok (word c 102) s := load 102 (by omega)
  have next : loadU64 d 119 s = .ok (word c 119) s := load 119 (by omega)
  rw [BackstopExit.change,CollectSequence.bind prior,
    CollectSequence.bind cool,CollectSequence.bind next,
    ← BackstopExitTime.eligible]
  simp only [bind_ok_iff,require_ok_iff,OwnerContext.one,canAsk]
  constructor
  · rintro ⟨_,⟨a,rfl⟩,_,⟨b,rfl⟩,done⟩
    exact ⟨⟨a,b⟩,done⟩
  · rintro ⟨⟨a,b⟩,done⟩
    exact ⟨_,⟨a,rfl⟩,_,⟨b,rfl⟩,done⟩

end Program.BackstopExitWrite
