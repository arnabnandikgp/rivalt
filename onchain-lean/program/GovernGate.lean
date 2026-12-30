import GovernMarket

namespace Program.GovernGate
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage OwnerScratch OwnerEvents
open OwnerAdmission (Meta storedAfter metaAfter)
open GovernInput
open GovernRoute
open OwnerPair (message program)

/-! Common admission for the three market mutations. Address witness
agreement is required even when a lookup would refuse the input. -/

structure Linked (s : SvmState) (i : Ptr) (xs : List SerializedAccSpec) (len : Ptr)
    (e : Env) (g p d m st : Raw) (ix : Bytes) : Prop where
  serialized : ValidSerializedInput s i xs len
  length : ix.length ≤ len.toNat
  input : BytesAt s (message i xs) ix
  space : 248 ≤ s.stackSp.toNat
  authority : GovernRoot.Linked s (accPtr i xs 0) (accPtr i xs 1) (accPtr i xs 2)
    (program i xs len) e g p d
  market : Image s (accPtr i xs 3) m
  status : Image s (accPtr i xs 4) st
  ms : m.data.length = 83
  ss : st.data.length = 51
  apart : (data i xs 3).toNat + 83 ≤ (data i xs 4).toNat
  tail : (data i xs 4).toNat + 51 ≤ (message i xs).toNat
  marketMatch : ∀ t, root i xs len s = .ok () t →
    GovernCheck.Derives e m [[109,97,114,107,101,116],field m 42 4]
      (GovernLookup.marketResult t (accPtr i xs 3) (program i xs len))
  stateMatch : ∀ t u, root i xs len s = .ok () t →
    GovernLookup.marketKey (accPtr i xs 3) (program i xs len) t = .ok () u →
    GovernCheck.Derives e st [[109,115,116,97,116,101],field m 42 4]
      (GovernMarket.stateResult u (t.stackSp-88) (accPtr i xs 4) (program i xs len))

theorem takeBytes {s : SvmState} {q : Ptr} {data : Bytes}
    (im : BytesAt s q data) (n : Nat) : BytesAt s q (data.take n) := by
  have bound := im.fits
  refine ⟨by rw [List.length_take];omega,?_⟩
  intro i hi
  rw [List.getElem_take]
  exact im.data i (by rw [List.length_take] at hi;omega)

/-- The program ID follows the full message, even when decoding a shorter tuple. -/
theorem trim {s : SvmState} {i len : Ptr} {xs : List SerializedAccSpec} {e : Env}
    {g p d m st : Raw} {ix : Bytes}
    (link : Linked s i xs len e g p d m st ix) (n : Nat) :
    Linked s i xs len e g p d m st (ix.take n) :=
  { link with input := takeBytes link.input n
              length := by have := link.length;rw [List.length_take];omega }

theorem terms {s : SvmState} {i len : Ptr} {xs : List SerializedAccSpec} {e : Env}
    {g p d m st : Raw} {ix : Bytes} {t : SvmState}
    (link : Linked s i xs len e g p d m st ix) (ok : root i xs len s = .ok () t) :
    GovernCheck.Spec t (GovernRoute.terms i xs len t) 88 (GovernContract.Pair e d m st) := by
  have frame := (GovernRoot.authority link.authority).frame _ ok
  have lev := frame.level
  have room := link.space
  exact GovernMarket.pair (if xs.length = 6 then 6007 else 6004) ⟨by omega,keyAfter link.authority.id frame,
    keyAfter link.authority.domainImage.info.address frame,after link.market frame,
    after link.status frame,link.ms,link.ss,link.marketMatch t ok,fun u => link.stateMatch t u ok⟩

def admitted (s : SvmState) (i : Ptr) (xs : List SerializedAccSpec) (len : Ptr) (u : SvmState) :=
  ∃ t, root i xs len s = .ok () t ∧ GovernRoute.terms i xs len t = .ok () u

theorem ready {s : SvmState} {i len : Ptr} {xs : List SerializedAccSpec} {e : Env}
    {g p d m st : Raw} {ix : Bytes}
    (link : Linked s i xs len e g p d m st ix) :
    (∃ u, admitted s i xs len u) ↔ GovernContract.Root e g p d ∧ GovernContract.Pair e d m st := by
  have head := GovernRoot.authority link.authority
  constructor
  · rintro ⟨u,t,a,b⟩
    exact ⟨head.iff.mp ⟨_,a⟩,(terms link a).iff.mp ⟨_,b⟩⟩
  · rintro ⟨h,k⟩
    obtain ⟨t,a⟩ := head.iff.mpr h
    obtain ⟨u,b⟩ := (terms link a).iff.mpr k
    exact ⟨u,t,a,b⟩

structure Images (s u : SvmState) (i : Ptr) (xs : List SerializedAccSpec)
    (m st : Raw) (ix : Bytes) : Prop where
  frame : Frame s u 248
  market : BytesAt u (data i xs 3) m.data
  status : BytesAt u (data i xs 4) st.data
  input : BytesAt u (message i xs) ix

theorem images {s : SvmState} {i len : Ptr} {xs : List SerializedAccSpec} {e : Env}
    {g p d m st : Raw} {ix : Bytes} {u : SvmState}
    (link : Linked s i xs len e g p d m st ix) (ok : admitted s i xs len u) :
    Images s u i xs m st ix := by
  obtain ⟨t,a,b⟩ := ok
  have f := compose ((GovernRoot.authority link.authority).frame _ a) ((terms link a).frame _ b)
  have above : s.stackSp.toNat ≤ (data i xs 4).toNat := link.status.above
  have tail := link.tail
  exact ⟨f,(after link.market f).bytes,(after link.status f).bytes,keepInput link.input
    (by omega) (below f)⟩

theorem passed {s : SvmState} {i len : Ptr} {xs : List SerializedAccSpec} {e : Env}
    {g p d m st : Raw} {ix : Bytes} {post : SvmState}
    (link : Linked s i xs len e g p d m st ix) (count : xs.length = 5)
    (ok : Govern.entry i s = .ok () post) : ∃ u, admitted s i xs len u := by
  rw [marketEntry link.serialized count,five,bind_ok_iff] at ok
  obtain ⟨⟨⟩,t,a,b⟩ := ok
  obtain ⟨⟨⟩,u,c,_⟩ := (bind_ok_iff ..).mp b
  exact ⟨u,t,a,c⟩

end Program.GovernGate
