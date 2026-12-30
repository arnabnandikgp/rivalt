import RestingSignal
import PlaceMask

namespace Program.RestingPayload
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open FundBuffer (Prefix Source)
open MakerInitRule (part)
variable {s t : SvmState} {p row : Ptr} {data : Bytes}

abbrev tag : Ptr := 0xdcb922011daff561

def terms (data : Bytes) : Bytes :=
  part data 10 32 ++ part data 50 32 ++ part data 42 8 ++
    part data 148 4 ++ part data 82 32 ++ part data 152 45

def payload (data : Bytes) (j : Nat) (total : Ptr) : Bytes :=
  encode 8 tag.toNat ++ [7] ++ terms data ++ part data j 16 ++
    part data (j+56) 1 ++ part data (j+32) 24 ++ encode 8 total.toNat

theorem size {j : Nat} (wide : 197 ≤ data.length) (endAt : j+57 ≤ data.length) (total : Ptr) :
    (payload data j total).length = 211 := by
  simp only [payload,terms,List.length_append,width,List.length_cons,List.length_nil,
    part,List.length_take,List.length_drop]
  omega

def copyTerms (p row : Ptr) : SolanaM Unit := do
  memcpy (p+16+9) (row+10) 32
  memcpy (p+16+41) (row+50) 32
  memcpy (p+16+73) (row+42) 8
  memcpy (p+16+81) (row+148) 4
  memcpy (p+16+85) (row+82) 32
  memcpy (p+16+117) (row+152) 45

theorem fields (h : Prefix 232 s t p (FundBuffer.headerBytes p 211 tag) 9)
    (d : Source s row data) (wide : 197 ≤ data.length) :
    ∃ u, copyTerms p row t = .ok () u ∧
      Prefix 232 s u p (FundBuffer.headerBytes p 211 tag ++ terms data) 162 := by
  obtain ⟨_,o1,a⟩ := h.field d 10 32 (by omega)
  obtain ⟨_,o2,b⟩ := a.field d 50 32 (by omega)
  obtain ⟨_,o3,c⟩ := b.field d 42 8 (by omega)
  obtain ⟨_,o4,e⟩ := c.field d 148 4 (by omega)
  obtain ⟨_,o5,f⟩ := e.field d 82 32 (by omega)
  obtain ⟨u,o6,g⟩ := f.field d 152 45 wide
  refine ⟨u,?_,?_⟩
  · unfold copyTerms
    refine (bind_ok_iff ..).mpr ⟨(),_,o1,?_⟩
    refine (bind_ok_iff ..).mpr ⟨(),_,o2,?_⟩
    refine (bind_ok_iff ..).mpr ⟨(),_,o3,?_⟩
    refine (bind_ok_iff ..).mpr ⟨(),_,o4,?_⟩
    refine (bind_ok_iff ..).mpr ⟨(),_,o5,?_⟩
    exact o6
  · simp only [terms,part,List.append_assoc] at g ⊢
    exact g

end Program.RestingPayload
