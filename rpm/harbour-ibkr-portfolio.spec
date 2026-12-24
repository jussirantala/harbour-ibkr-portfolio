Name:       harbour-ibkr-portfolio
Summary:    Read-only portfolio viewer for the IBKR Client Portal Gateway
Version:    0.2.0
Release:    1
License:    PolyForm-Noncommercial-1.0.0
URL:        https://github.com/jussirantala/harbour-ibkr-portfolio
Source0:    %{name}-%{version}.tar.bz2
Obsoletes:  harbour-ibkrfish < 0.2.0
Requires:   sailfishsilica-qt5 >= 0.10.9
Requires:   nemo-qml-plugin-configuration-qt5
BuildRequires:  pkgconfig(sailfishapp) >= 1.0.2
BuildRequires:  pkgconfig(Qt5Core)
BuildRequires:  pkgconfig(Qt5Qml)
BuildRequires:  pkgconfig(Qt5Quick)
BuildRequires:  pkgconfig(Qt5Network)
BuildRequires:  desktop-file-utils

%description
Shows accounts, balances, daily and unrealized P&L and positions from a
locally running Interactive Brokers Client Portal Gateway. Read-only: it
never places or modifies orders. Not affiliated with Interactive Brokers.

%prep
%setup -q -n %{name}-%{version}

%build
%qmake5
make %{?_smp_mflags}

%install
rm -rf %{buildroot}
%qmake5_install
desktop-file-install --delete-original --dir %{buildroot}%{_datadir}/applications \
    %{buildroot}%{_datadir}/applications/*.desktop

%files
%defattr(-,root,root,-)
%{_bindir}/%{name}
%{_datadir}/%{name}
%{_datadir}/applications/%{name}.desktop
%{_datadir}/icons/hicolor/*/apps/%{name}.png
