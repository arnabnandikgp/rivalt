import LaneCashProvision

namespace Program.LaneCashWindow
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open LaneEndField (same len)
open CollectPoolLocator (Located Data Layout)
open AccountView (dataPtr)
open CollectTable (Table input)
open CollectSearch (following)
variable {s t : SvmState} {p : Ptr} {i : Nat} {D : Layout} {rows : List Raw} {cursor : Ptr}
    {w : Raw} {r : Ptr}

def Window (D : Layout) (rows : List Raw) :=
  ∀ w ∈ rows, D.base+88 ≤ (D.ptr w.account.key).toNat ∧
    ∀ k, D.size k = 76 ∨ D.size k = 88 →
      (D.ptr k).toNat+D.size k+88 ≤ (D.ptr w.account.key).toNat ∨
      (D.ptr w.account.key).toNat ≤ (D.ptr k).toNat

def Headers (D : Layout) (s t : SvmState) (rows : List Raw) :=
  ∀ w ∈ rows, ∀ j : Ptr, (D.ptr w.account.key).toNat ≤ j.toNat+88 →
    j.toNat < (D.ptr w.account.key).toNat → t.mem j = s.mem j

theorem change {new : Raw} (im : GovernInput.Image (input s) p w) (hi : p.toNat+331 < 2^64)
    (same : new.account = w.account) (size : new.data.length = w.data.length)
    (ex : new.executable = w.executable) (data : BytesAt t (dataPtr p) new.data)
    (hold : ∀ j : Ptr, p.toNat ≤ j.toNat → j.toNat < p.toNat+88 → t.mem j = s.mem j) :
    GovernInput.Image (input t) p new := by
  have off (i : Nat) (lo : i ≤ 88) :
      (p+UInt64.ofNat i).toNat = p.toNat+i := u64_add_ofNat_toNat_noWrap (by omega)
  have held (i : Nat) (bs : Bytes) (src : BytesAt (input s) (p+UInt64.ofNat i) bs)
      (fit : i+bs.length ≤ 88) : BytesAt (input t) (p+UInt64.ofNat i) bs := by
    have pos := off i (by omega)
    exact FundEvent.move src (fun j _ _ => hold j (by omega) (by omega))
  refine ⟨⟨im.info.above,(hold p (by omega) (by omega)).trans im.info.marker,?_,?_,?_,im.info.room⟩,
    im.above,⟨data.fits,data.data⟩,?_,im.flag,ex.trans im.dataAccount⟩
  · rw [same]
    exact ⟨im.info.address.above,held 8 _ im.info.address.bytes (by rw [width];decide)⟩
  · rw [same]
    exact ⟨im.info.program.above,held 40 _ im.info.program.bytes (by rw [width];decide)⟩
  · rw [size]
    exact held 80 _ im.info.length (by rw [width];decide)
  · have flag : (p+ABI.accIsWritableOffset).toNat = p.toNat+2 := off 2 (by decide)
    have eq : (input t).readU8 (p+ABI.accIsWritableOffset) =
        (input s).readU8 (p+ABI.accIsWritableOffset) := hold _ (by omega) (by omega)
    rw [eq,same]
    exact im.writable

theorem rebuild (tab : Table s cursor rows) (atPtr : Located D.ptr cursor rows)
    (hold : Headers D s t rows) (f : Raw → Raw)
    (spec : ∀ w ∈ rows, (f w).account = w.account ∧ (f w).data.length = w.data.length ∧
      (f w).executable = w.executable)
    (data : Data D t (rows.map f)) : Table t cursor (rows.map f) := by
  induction rows generalizing cursor with
  | nil => trivial
  | cons w rows ih =>
    obtain ⟨same,len,ex⟩ := spec w (by simp)
    have im := data (f w) (by simp)
    rw [same,atPtr.1] at im
    have hi := tab.2.1
    have off : (dataPtr cursor).toNat = cursor.toNat+88 :=
      u64_add_ofNat_toNat_noWrap (k:=88) (by omega)
    have hdr := hold w (by simp)
    rw [atPtr.1,off] at hdr
    rw [List.map_cons,CollectTable.Table]
    refine ⟨change tab.1 hi same len ex im (fun j _ _ => hdr j (by omega) (by omega)),hi,?_⟩
    have next : following cursor (f w) = following cursor w := by rw [following,following,len]
    rw [next]
    exact ih tab.2.2 atPtr.2 (fun r hr => hold r (List.mem_cons_of_mem _ hr))
      (fun r hr => spec r (List.mem_cons_of_mem _ hr)) (fun r hr => data r
        (by rw [List.map_cons];exact List.mem_cons_of_mem _ hr))

end Program.LaneCashWindow
